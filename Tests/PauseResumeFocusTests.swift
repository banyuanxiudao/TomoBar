@main
enum PauseResumeFocusTests {
    static func main() {
        testPausingWorkTurnsFocusOff()
        testResumingWorkTurnsFocusOn()
        testRestPauseAndResumeLeaveFocusUnchanged()
        testDisabledWorkFocusRemainsUnchanged()
        print("4 pause/resume focus tests passed")
    }

    private static func testPausingWorkTurnsFocusOff() {
        expect(PauseFocusPolicy.focusState(isPaused: true, isWorking: true, focusOnWork: true) == false)
    }

    private static func testResumingWorkTurnsFocusOn() {
        expect(PauseFocusPolicy.focusState(isPaused: false, isWorking: true, focusOnWork: true) == true)
    }

    private static func testRestPauseAndResumeLeaveFocusUnchanged() {
        expect(PauseFocusPolicy.focusState(isPaused: true, isWorking: false, focusOnWork: true) == nil)
        expect(PauseFocusPolicy.focusState(isPaused: false, isWorking: false, focusOnWork: true) == nil)
    }

    private static func testDisabledWorkFocusRemainsUnchanged() {
        expect(PauseFocusPolicy.focusState(isPaused: true, isWorking: true, focusOnWork: false) == nil)
        expect(PauseFocusPolicy.focusState(isPaused: false, isWorking: true, focusOnWork: false) == nil)
    }

    private static func expect(_ condition: @autoclosure () -> Bool) {
        guard condition() else { fatalError("Pause/resume focus policy assertion failed") }
    }
}
