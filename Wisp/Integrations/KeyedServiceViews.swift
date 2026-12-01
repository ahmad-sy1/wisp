import AppKit
import SwiftUI

// Views every keyed service shares: its Settings page (board 23), its Home tile (board 16)
// and the small pills in its tab.

/// What *Test* found.
enum KeyTestResult: Equatable {
    case testing
    case works(String)
    case failed(String)
}

/// Settings → a keyed service (board 23): what it does, the key with *Test*, its switches and
/// how often it checks.
struct KeyedSettingsPage<Toggles: View>: View {
    let title: String
    let subtitle: String
    /// "Connected · test mode", top right; `nil` hides it.
    let status: (text: String, color: Color)?
    let keyLabel: String
    let keyPrompt: String
    let help: String
    var note: String = String(localized: "Checks every 5 minutes while the Mac is awake. Turn off to keep 0 % CPU when closed.")
    var hasStoredKey: Bool
    /// Tests what is typed, or the stored key when the field is empty, and stores a new key that works.
    let test: (String) async -> KeyTestResult
    let disconnect: () -> Void
    @ViewBuilder var toggles: Toggles

    @State private var key = ""
    @State private var result: KeyTestResult?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: title).font(.system(size: 17, weight: .bold))
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                if let status {
                    Text(status.text)
                        .font(.system(size: 12.5))
                        .foregroundStyle(status.color)
                        .padding(.horizontal, 10)
                        .frame(height: 21)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().strokeBorder(Theme.lineStrong, lineWidth: 1))
                }
            }
            .padding(.bottom, 23)

            keyCard
                .padding(.bottom, 16)

            VStack(spacing: 0) {
                Group(subviews: toggles) { rows in
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        if index > 0 { Rectangle().fill(Theme.cardBorder).frame(height: 1).padding(.horizontal, 17) }
                        row
                    }
                }
            }
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: Theme.cardCorner).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Theme.cardBorder, lineWidth: 1))
            .padding(.bottom, 20)

            Text(note)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 29)
        .padding(.top, 22)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var keyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(keyLabel).font(.system(size: 13, weight: .semibold))
                .padding(.bottom, 9)
            HStack(spacing: 9) {
                ZStack(alignment: .leading) {
                    if key.isEmpty {
                        Text(verbatim: hasStoredKey ? "••••••••••••••••••••" : keyPrompt)
                            .font(.system(size: 13))
                            .foregroundStyle(hasStoredKey ? Theme.textPrimary : Theme.textFaint)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    SecureField(keyLabel, text: $key, prompt: Text(verbatim: ""))
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($focused)
                        .onSubmit(runTest)
                }
                .padding(.horizontal, 12)
                .frame(height: 29)
                .background(RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous).fill(Theme.panel))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous)
                        .strokeBorder(focused ? Preferences.shared.accent.color : Theme.lineStrong, lineWidth: 1))
                Button(action: runTest) {
                    if result == .testing {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Test")
                    }
                }
                .buttonStyle(SecondaryButtonStyle(height: 29))
                .disabled(result == .testing || (key.isEmpty && !hasStoredKey))
            }
            .padding(.bottom, 9)
            if let line = resultLine {
                Text(line.text)
                    .font(.system(size: 12))
                    .foregroundStyle(line.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
            }
            Text(help)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if hasStoredKey {
                Button("Remove key", action: disconnect)
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.redText)
                    .padding(.top, 10)
            }
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cardCorner).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Theme.cardBorder, lineWidth: 1))
    }

    private var resultLine: (text: String, color: Color)? {
        switch result {
        case .works(let text): (text, Theme.ok)
        case .failed(let text): (text, Theme.redText)
        case .testing, nil: nil
        }
    }

    private func runTest() {
        guard result != .testing else { return }
        let typed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty || hasStoredKey else { return }
        result = .testing
        Task {
            let outcome = await test(typed)
            result = outcome
            if case .works = outcome { key = "" }
        }
    }
}

/// A row with a checkbox on the right (board 23).
struct KeyedCheckRow: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        HStack {
            Text(title).font(.system(size: 13.5))
            Spacer(minLength: 12)
            Button {
                isOn.toggle()
            } label: {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(isOn ? Preferences.shared.accent.color : Theme.panel)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(isOn ? .clear : Theme.textSecondary, lineWidth: 1.5)
                    )
                    .overlay {
                        if isOn {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: 15, height: 15)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(isOn ? "On" : "Off"))
        }
        .padding(.horizontal, 17)
        .frame(height: 38)
    }
}

/// A tile on Home (board 16): what and when on top, one big value, and a word of context.
struct HomeServiceTile: View {
    let label: String
    let value: String
    var valueColor: Color = Theme.textPrimary
    let detail: String
    var detailColor: Color = Theme.textSecondary
    let place: HomePlace
    /// More lines in a medium or large place.
    var lines: [String] = []

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                if place != .small, !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(lines.prefix(place == .large ? 3 : 2).enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line).font(.system(size: 12)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                        }
                    }
                    .padding(.top, 8)
                }
                Spacer(minLength: 4)
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(verbatim: value)
                        .font(.system(size: 20, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Text(detail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(detailColor)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// A word in a thin capsule: *Test mode*, *Bounced*, *Delivered* (boards 17, 18).
struct ServiceWordPill: View {
    let text: String
    let color: Color
    var height: CGFloat = 20

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .frame(height: height)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.lineStrong, lineWidth: 1))
    }
}

/// The tab of a keyed service without a key, or with one it no longer accepts.
struct KeyedStateCard: View {
    let service: String
    let status: KeyedServiceStatus
    let openSettings: () -> Void

    var body: some View {
        switch status {
        case .rejected(let since):
            IntegrationStateCard(
                symbol: "key", isProblem: true, title: String(localized: "\(service) stopped accepting the key"),
                message: String(
                    localized: "Since \(since.formatted(date: .omitted, time: .shortened)). Paste a new key in Settings.")
            ) {
                Button("Settings", action: openSettings).buttonStyle(AccentButtonStyle())
            }
        default:
            IntegrationStateCard(
                symbol: "key", title: String(localized: "Connect \(service)"),
                message: String(localized: "Paste a key in Settings. wisp only reads, and keeps the key in the Keychain.")
            ) {
                Button("Settings", action: openSettings).buttonStyle(AccentButtonStyle())
            }
        }
    }
}
