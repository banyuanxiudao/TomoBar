import Foundation

struct BreakReminderPolicy {
    struct ReplacesCompletionAlert {}

    private(set) var intervalID = UUID()
    private var didFinishWork = false

    mutating func beginInterval() -> UUID {
        intervalID = UUID()
        didFinishWork = false
        return intervalID
    }

    mutating func workDidExpire(isWorking: Bool, isEnabled: Bool) -> Bool {
        guard isWorking, !didFinishWork else { return false }
        didFinishWork = true
        return isEnabled
    }
}
