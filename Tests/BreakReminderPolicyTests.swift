import Foundation

private let defaultsSuite = "TomoBarBreakReminderTests.\(UUID().uuidString)"

@main
@MainActor
enum BreakReminderPolicyTests {
    static func main() async {
        defer { UserDefaults(suiteName: defaultsSuite)?.removePersistentDomain(forName: defaultsSuite) }
        await check(.fullScreen, enabled: false, expected: [.tomato])
        await check(.fullScreen, enabled: true, expected: [.tomato])
        await check(.fullScreen, enabled: false, longRest: true, expected: [.tomato], state: .longRest)
        await check(.disabled, enabled: false, expected: [])
        await check(.disabled, enabled: true, expected: [.tomato])
        await check(.notify, enabled: false, expected: [.systemRestStarted])
        await check(.notify, enabled: true, expected: [.tomato])
        await check(.fullScreen, enabled: false, endsSession: true, expected: [.systemSession], state: .idle)
        await check(.fullScreen, enabled: true, endsSession: true, expected: [.tomato], state: .idle)

        for style in [NotifyStyle.small, .big] {
            let choice = makeTimer(.notify, enabled: true)
            choice.notify.notifyStyle = style
            await expire(choice)
            expect(choice.alerts == [.tomato] && choice.isWorking && choice.paused, "work choice waits behind tomato")
            await expire(choice)
            expect(choice.alerts == [.tomato], "paused tick does not repeat tomato")
            choice.notify.dismissReminder()
            choice.notify.dismissReminder()
            expect(choice.alerts == [.tomato, .customChoice], "dismissal reveals the original choice exactly once")

            let stopped = makeTimer(.notify, enabled: true)
            stopped.notify.notifyStyle = style
            await expire(stopped)
            stopped.startStop()
            stopped.notify.dismissReminder()
            expect(stopped.alerts == [.tomato] && stopped.stateMachine.state == .idle, "no stale choice after stopping")

            let traditional = makeTimer(.notify, enabled: false)
            traditional.notify.notifyStyle = style
            await expire(traditional)
            expect(traditional.alerts == [.customChoice], "disabled reminder preserves custom choice")
        }

        for state in [TBStateMachineStates.shortRest, .longRest] {
            let expected: TestAlert = state == .longRest ? .longRestReminder : .shortRestReminder
            let rest = makeTimer(.fullScreen, enabled: false, initial: state)
            await expire(rest)
            await expire(rest)
            expect(rest.alerts == [expected] && rest.paused && rest.stateMachine.state == state,
                   "rest end waits behind a single lightweight reminder")
            rest.notify.dismissReminder()
            let workID = rest.breakReminderPolicy.intervalID
            rest.notify.dismissReminder()
            expect(rest.isWorking && !rest.paused && rest.breakReminderPolicy.intervalID == workID,
                   "dismissal starts work exactly once")

            let auto = makeTimer(.fullScreen, enabled: true, initial: state)
            auto.notify.mask.maskAutoResumeWork = true
            await expire(auto)
            let autoID = auto.breakReminderPolicy.intervalID
            auto.notify.dismissReminder()
            expect(auto.alerts == [expected] && auto.isWorking && auto.breakReminderPolicy.intervalID == autoID,
                   "auto resume starts immediately and is not restarted on dismissal")

            let stopped = makeTimer(.fullScreen, enabled: false, initial: state)
            await expire(stopped)
            stopped.startStop()
            stopped.notify.dismissReminder()
            expect(stopped.stateMachine.state == .idle, "stale rest reminder cannot restart a stopped timer")
        }

        let systemRest = makeTimer(.notify, enabled: true, initial: .shortRest)
        await expire(systemRest)
        expect(systemRest.alerts == [.systemRestFinished] && systemRest.isWorking, "system rest notification is unchanged")

        let endAtRest = makeTimer(.fullScreen, enabled: true, initial: .shortRest)
        endAtRest.sessionStopAfter = .shortRest
        await expire(endAtRest)
        expect(endAtRest.alerts == [.systemSession] && endAtRest.stateMachine.state == .idle, "rest can still finish the session")

        let skipRest = makeTimer(.fullScreen, enabled: true, initial: .shortRest)
        skipRest.skipInterval()
        expect(skipRest.alerts.isEmpty && skipRest.isWorking, "skipping rest does not remind")

        let skip = makeTimer(.fullScreen, enabled: true)
        skip.skipInterval()
        expect(skip.alerts == [.maskRestStarted], "skip still uses legacy rest-start mask, not tomato")

        let stop = makeTimer(.fullScreen, enabled: true)
        stop.startStop()
        await expire(stop)
        expect(stop.alerts.isEmpty, "manual stop and queued tick do not remind")

        let pause = makeTimer(.fullScreen, enabled: true)
        pause.pauseResume()
        await drainMainQueue()
        await expire(pause)
        expect(pause.alerts.isEmpty, "manual pause does not remind")

        let overrun = makeTimer(.fullScreen, enabled: true)
        await expire(overrun, secondsAgo: 70)
        expect(overrun.alerts.isEmpty && overrun.stateMachine.state == .idle, "sleep overrun is not natural completion")

        let next = makeTimer(.fullScreen, enabled: false)
        let oldID = next.breakReminderPolicy.intervalID
        await expire(next)
        next.onTimerTick(intervalID: oldID)
        await drainMainQueue()
        expect(next.alerts == [.tomato], "stale work tick does not repeat reminder")
        next.handleUserChoiceAction(.nextInterval)
        await expire(next)
        expect(next.alerts == [.tomato, .tomato], "later work interval reminds again")
        print("29 break reminder scenarios passed")
    }

    private static func check(_ mode: AlertMode, enabled: Bool, longRest: Bool = false,
                              endsSession: Bool = false, expected: [TestAlert], state: TBStateMachineStates = .shortRest) async {
        let timer = makeTimer(mode, enabled: enabled)
        if longRest { timer.currentWorkInterval = timer.currentPresetInstance.workIntervalsInSet }
        if endsSession { timer.sessionStopAfter = .work }
        await expire(timer)
        expect(timer.stateMachine.state == state && timer.alerts == expected, "\(mode) / \(enabled): \(timer.alerts), expected \(expected)")
        if !endsSession { expect(timer.player.dings == 1, "work completion still plays ding") }
    }

    private static func makeTimer(_ mode: AlertMode, enabled: Bool, initial: TBStateMachineStates = .work) -> TBTimer {
        let timer = TBTimer(initial: initial)
        timer.notify.alertMode = mode
        timer.notify.notifyStyle = .notifySystem
        timer.showBreakReminder = enabled
        return timer
    }

    private static func expire(_ timer: TBTimer, secondsAgo: TimeInterval = 1) async {
        timer.finishTime = Date().addingTimeInterval(-secondsAgo)
        timer.onTimerTick(intervalID: timer.breakReminderPolicy.intervalID)
        await drainMainQueue()
    }

    private static func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ reason: String) {
        guard condition() else { fatalError(reason) }
    }
}

enum TestAlert: Equatable {
    case shortRestReminder, longRestReminder
    case tomato, systemRestStarted, systemRestFinished, systemSession, customChoice, customSession, maskRestStarted, maskRestFinished
}

protocol DropdownDescribable {}
enum UserChoiceAction { case nextInterval, skipInterval, addMinute, addTwoMinutes, addFiveMinutes, stop, close, restart }
enum Default {
    static let alertMode = AlertMode.notify
    static let notifyStyle = NotifyStyle.big
}

final class SystemNotifyHelper {
    var alerts = [TestAlert]()
    init(skipHandler: () -> Void) {}
    func restStarted(isLong: Bool) { alerts.append(.systemRestStarted) }
    func restFinished() { alerts.append(.systemRestFinished) }
    func sessionComplete() { alerts.append(.systemSession) }
}

final class CustomNotifyHelper {
    var alerts = [TestAlert]()
    init(userChoiceHandler: (UserChoiceAction) -> Void) {}
    func showIntervalComplete(state: TBStateMachineStates, nextIsLongRest: Bool, notifyStyle: NotifyStyle) { alerts.append(.customChoice) }
    func showSessionComplete(notifyStyle: NotifyStyle) { alerts.append(.customSession) }
    func showPreview(notifyStyle: NotifyStyle) {}
    func hide() {}
}

final class MaskHelper {
    var alerts = [TestAlert]()
    var maskAutoResumeWork = false
    var maskBlockActions = false
    init(skipHandler: () -> Void, userChoiceHandler: (UserChoiceAction) -> Void) {}
    func show(isLong: Bool, isRestStarted: Bool, blockActions: Bool = false) {
        alerts.append(isRestStarted ? .maskRestStarted : .maskRestFinished)
    }
    func hide() {}
}

@MainActor
final class BreakReminder {
    var alerts = [TestAlert]()
    private var onDismiss: (() -> Void)?
    init() { Self.latest = self }
    private(set) static var latest: BreakReminder?
    func show(titleKey: String = "BreakReminder.title", onDismiss: (() -> Void)? = nil) {
        switch titleKey {
        case "BreakReminder.title": alerts.append(.tomato)
        case "MaskNotification.restFinished.shortBreak.title": alerts.append(.shortRestReminder)
        case "MaskNotification.restFinished.longBreak.title": alerts.append(.longRestReminder)
        default: fatalError("Unexpected reminder title: \(titleKey)")
        }
        self.onDismiss = onDismiss
    }
    func dismiss() {
        let completion = onDismiss
        onDismiss = nil
        completion?()
    }
    static func reset() { latest = nil }
}

extension TBNotify {
    @MainActor func dismissReminder() { BreakReminder.latest?.dismiss() }
}

final class TBTimer {
    let notify: TBNotify
    var stateMachine: TBStateMachine
    var timer: Int? = 1
    var breakReminderPolicy = BreakReminderPolicy()
    var showBreakReminder = false
    var paused = false
    var pausedTimeRemaining: TimeInterval = 0
    var pausedTimeElapsed: TimeInterval = 0
    var startTime = Date()
    var finishTime = Date.distantFuture
    let overrunTimeLimit: TimeInterval = -60
    var startWith = TBStateMachineStates.work
    var sessionStopAfter = TBStateMachineStates.idle
    var currentWorkInterval = 1
    var currentPresetInstance = Preset()
    let player = Player()
    let dnd = Focus()
    var isWorking: Bool { stateMachine.state == .work }
    var isLongRest: Bool { stateMachine.state == .longRest }
    @MainActor var alerts: [TestAlert] {
        (BreakReminder.latest?.alerts ?? []) + notify.system.alerts + notify.custom.alerts + notify.mask.alerts
    }

    @MainActor init(initial: TBStateMachineStates) {
        let defaults = UserDefaults(suiteName: defaultsSuite)!
        notify = TBNotify(skipHandler: {}, userChoiceHandler: { _ in }, defaults: defaults)
        stateMachine = TBStateMachine(state: initial)
        BreakReminder.reset()
        setupStateMachine()
        startStateTimer()
    }

    func updateDisplay() {}
    func setStateIcon() {}
    func setPauseIcon() {}
    func startStateTimer() {
        timer = 1
        finishTime = Date.distantFuture
        _ = breakReminderPolicy.beginInterval()
    }
    func stopTimer() { timer = nil }
}

struct Preset {
    let workIntervalsInSet = 4
    let focusOnWork = false
}

final class Player {
    var dings = 0
    func initPlayers() {}
    func deinitPlayers() {}
    func playWindup() {}
    func playDing() { dings += 1 }
    func startTicking(isPaused: Bool = false) {}
    func stopTicking() {}
}

struct Focus {
    func set(focus: Bool, completion: ((Bool) -> Void)? = nil) { completion?(true) }
}

struct TBLogEventTransition { init(fromContext: TBStateMachine.Context) {} }
struct TestLogger { func append(event: TBLogEventTransition) {} }
let logger = TestLogger()
