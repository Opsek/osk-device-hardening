import XCTest
@testable import Data

final class OsascriptEscaperTests: XCTestCase {
    func testEscapePassesThroughPlainAscii() {
        XCTAssertEqual(OsascriptEscaper.escape("hello world"), "hello world")
    }

    func testEscapesDoubleQuote() {
        XCTAssertEqual(OsascriptEscaper.escape(#"say "hi""#), #"say \"hi\""#)
    }

    func testEscapesBackslash() {
        XCTAssertEqual(OsascriptEscaper.escape(#"path\to\file"#), #"path\\to\\file"#)
    }

    func testEscapesBothBackslashAndQuoteIndependently() {
        XCTAssertEqual(
            OsascriptEscaper.escape(#"\"mixed\""#),
            #"\\\"mixed\\\""#
        )
    }

    func testPosixQuoteLeavesSafeArgsAlone() {
        XCTAssertEqual(OsascriptEscaper.posixQuote("recommended"), "recommended")
        XCTAssertEqual(OsascriptEscaper.posixQuote("--paranoid"), "--paranoid")
        XCTAssertEqual(OsascriptEscaper.posixQuote("/usr/bin/env"), "/usr/bin/env")
    }

    func testPosixQuoteWrapsArgsWithSpaces() {
        XCTAssertEqual(
            OsascriptEscaper.posixQuote("with spaces"),
            "'with spaces'"
        )
    }

    func testPosixQuoteEscapesEmbeddedSingleQuote() {
        XCTAssertEqual(
            OsascriptEscaper.posixQuote("it's"),
            #"'it'\''s'"#
        )
    }

    func testJoinShellCommand() {
        let cmd = OsascriptEscaper.joinShellCommand(
            executable: URL(fileURLWithPath: "/path/to/main.sh"),
            arguments: ["--paranoid", "--yes"]
        )
        XCTAssertEqual(cmd, "/path/to/main.sh --paranoid --yes")
    }

    func testBuildAdminInvocationProducesCorrectArgv() {
        let (executable, arguments) = OsascriptEscaper.buildAdminInvocation(
            shellCommand: "/usr/bin/id -u"
        )
        XCTAssertEqual(executable.path, "/usr/bin/osascript")
        XCTAssertEqual(arguments.count, 2)
        XCTAssertEqual(arguments[0], "-e")
        XCTAssertEqual(
            arguments[1],
            #"do shell script "export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin && /usr/bin/id -u" with administrator privileges"#
        )
    }
}
