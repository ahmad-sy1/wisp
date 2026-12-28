/// Switches something on and off that takes a moment, during which the wish can change.
///
/// Core Audio runs the main run loop while a tap stops, so a view that appears in those ~50 ms
/// asks before the change is done. That call isn't lost: the wish is looked at again as soon
/// as the change is finished.
@MainActor
final class SettledSwitch {
    private(set) var isOn = false
    private var isBusy = false
    private var askedAgain = false
    private var restartAsked = false

    /// `restart`: off first, when it is on. `start` says whether it worked; a failure isn't
    /// retried until the next call.
    func settle(restart: Bool = false, wanted: () -> Bool, start: () -> Bool, stop: () -> Void) {
        restartAsked = restartAsked || restart
        askedAgain = true
        guard !isBusy else { return }
        isBusy = true
        while askedAgain {
            askedAgain = false
            if isOn, restartAsked || !wanted() {
                stop()
                isOn = false
            }
            // A fresh start covers every restart asked for until here.
            restartAsked = false
            if !isOn, wanted() { isOn = start() }
        }
        isBusy = false
    }
}
