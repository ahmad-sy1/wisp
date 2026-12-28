import Foundation
import IOKit.ps

/// Live spectrum of what is playing, for the Music tab and the closed-notch wings.
///
/// Runs only while something shows it and music plays; otherwise the tap is torn
/// down and nothing runs.
@MainActor
final class Spectrum: ObservableObject {
    static let shared = Spectrum()
    nonisolated static let bandCount = 24
    nonisolated static let miniBandCount = 8

    enum Consent: String { case notAsked, allowed, declined }

    /// The fast-changing numbers live in `SpectrumLevels`, so only the views that
    /// draw them redraw 30 times a second.
    let levels = SpectrumLevels.shared
    @Published private(set) var isRunning = false
    @Published private(set) var consent: Consent {
        didSet { UserDefaults.standard.set(consent.rawValue, forKey: Self.consentKey) }
    }

    private static let consentKey = "spectrumConsent"
    private let tap = AudioTap()
    private let tapSwitch = SettledSwitch()
    private var source: String?
    private var playing = false
    /// Who currently shows the spectrum ("tab", "wings"); it runs only while someone does.
    private var viewers: Set<String> = []
    private var lastPublish = Date.distantPast
    private var onBattery = false
    private var powerSource: CFRunLoopSource?

    private init() {
        consent = Consent(rawValue: UserDefaults.standard.string(forKey: Self.consentKey) ?? "") ?? .notAsked
    }

    func allow() {
        consent = .allowed
        reevaluate()
    }

    func decline() {
        consent = .declined
        reevaluate()
    }

    /// A view that shows the spectrum appeared (`true`) or went away.
    func setVisible(_ visible: Bool, by viewer: String) {
        if visible { viewers.insert(viewer) } else { viewers.remove(viewer) }
        reevaluate()
    }

    /// What plays now: the app's bundle id and whether it is playing.
    func setPlayback(source newSource: String?, playing isPlaying: Bool) {
        let sourceChanged = newSource != source
        source = newSource
        playing = isPlaying
        reevaluate(restart: sourceChanged)
    }

    private var isWanted: Bool { consent == .allowed && playing && !viewers.isEmpty }

    private func reevaluate(restart: Bool = false) {
        tapSwitch.settle(restart: restart, wanted: { isWanted }, start: start, stop: stop)
    }

    /// Whether the tap runs now.
    private func start() -> Bool {
        watchPower()
        let deliver: @Sendable (SpectrumFrame) -> Void = { frame in
            Task { @MainActor in Spectrum.shared.publish(frame) }
        }
        do {
            try tap.start(bundlePrefix: source, onFrame: deliver)
            isRunning = true
        } catch AudioTap.TapError.noProcess {
            // The playing app isn't an audio process we can see (yet): listen to everything.
            do {
                try tap.start(bundlePrefix: nil, onFrame: deliver)
                isRunning = true
            } catch {
                isRunning = false
            }
        } catch {
            NSLog("wisp: spectrum tap failed: \(error)")
            isRunning = false
        }
        return isRunning
    }

    private func stop() {
        tap.stop()
        isRunning = false
        levels.reset()
    }

    /// Keeps `onBattery` current. macOS calls back when the power source changes, so
    /// nothing is polled; set up the first time the spectrum runs.
    private func watchPower() {
        guard powerSource == nil else { return }
        readPower()
        let source = IOPSNotificationCreateRunLoopSource(
            { _ in
                Task { @MainActor in Spectrum.shared.readPower() }
            }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
        powerSource = source
    }

    private func readPower() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return }
        onBattery = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
    }

    private func publish(_ new: SpectrumFrame) {
        guard isRunning else { return }
        // 30 updates a second is plenty for the eye; on battery the saver makes do with 12.
        let fps: Double = onBattery && Preferences.shared.spectrumBatterySaver ? 12 : 30
        let now = Date()
        guard now.timeIntervalSince(lastPublish) >= 1 / fps else { return }
        lastPublish = now
        levels.update(new)
    }
}

/// Live levels for drawing: bands at 30 frames a second, the text summary
/// (bass / mid / treble, loudness) four times a second so numbers stay readable.
@MainActor
final class SpectrumLevels: ObservableObject {
    static let shared = SpectrumLevels()

    @Published private(set) var bands = SpectrumFrame.silent.bands
    @Published private(set) var summary = SpectrumFrame.silent
    private var lastSummary = Date.distantPast

    /// The eight wider bands for the closed notch.
    var miniBands: [Float] {
        let group = Spectrum.bandCount / Spectrum.miniBandCount
        return (0..<Spectrum.miniBandCount).map { i in
            bands[(i * group)..<((i + 1) * group)].max() ?? 0
        }
    }

    fileprivate func update(_ frame: SpectrumFrame) {
        bands = frame.bands
        let now = Date()
        if now.timeIntervalSince(lastSummary) >= 0.25 {
            lastSummary = now
            summary = frame
        }
    }

    fileprivate func reset() {
        bands = SpectrumFrame.silent.bands
        summary = .silent
    }
}
