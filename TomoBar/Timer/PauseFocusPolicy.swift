enum PauseFocusPolicy {
    static func focusState(isPaused: Bool, isWorking: Bool, focusOnWork: Bool) -> Bool? {
        guard isWorking, focusOnWork else { return nil }
        return !isPaused
    }
}
