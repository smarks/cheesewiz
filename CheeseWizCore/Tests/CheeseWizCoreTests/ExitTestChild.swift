import Foundation
import Testing

/// What every exit test's child process does for itself, and how its test hears of it.
///
/// A child's output reaches its test only when the child exits as the test expected. So a
/// failure the child can describe is printed and the exit left as a success, and the test
/// records what was printed. Only an end the child does not control, a crash, shows as
/// the wrong exit.
enum ExitTestChild {
    private static let failureMark = "exit-test-child-failed: "

    /// Ends the process if it has not finished in half a minute. A child that hangs
    /// outlasts its test's time limit, which stops the wait and not the child. Call it
    /// first.
    static func endIfStillRunningAfterHalfAMinute() {
        signal(SIGALRM) { _ in
            // Only what is safe inside a signal handler: fixed bytes and a plain write.
            let message: StaticString = "\nexit-test-child-failed: still running after 30 seconds\n"
            _ = write(STDOUT_FILENO, message.utf8Start, message.utf8CodeUnitCount)
            _exit(EXIT_SUCCESS)
        }
        alarm(30)
    }

    /// Says what went wrong, for the test to record, and ends the process.
    static func fail(_ reason: String) -> Never {
        print(failureMark + reason)
        exit(EXIT_SUCCESS)
    }

    /// What the child printed. Anything it said went wrong is recorded as an issue.
    static func output(
        of result: ExitTest.Result?,
        sourceLocation: SourceLocation = #_sourceLocation
    ) -> String {
        let output = String(decoding: result?.standardOutputContent ?? [], as: UTF8.self)
        for line in output.split(whereSeparator: \.isNewline) where line.hasPrefix(failureMark) {
            Issue.record(Comment(rawValue: String(line)), sourceLocation: sourceLocation)
        }
        return output
    }
}
