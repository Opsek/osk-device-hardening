import XCTest
import Domain
@testable import Data

/// Plays main.sh --generate-mdm --mdm-stdout: prints the profile between the
/// generator's marker lines. Tests replace `behavior` to print something else.
final class FakeMDMGeneratorShell: ShellExecuting, @unchecked Sendable {
    private(set) var invocations: [ScriptInvocation] = []
    /// Takes the requested flavor and returns the stdout main.sh would print.
    var behavior: (String) throws -> String = { flavor in
        FakeMDMGeneratorShell.stdout(wrapping: FakeMDMGeneratorShell.profile(flavor: flavor))
    }

    func run(_ invocation: ScriptInvocation) async throws -> ScriptResult {
        invocations.append(invocation)
        let args = invocation.arguments
        let flavor = args[args.firstIndex(of: "--mdm-profile")! + 1]
        let stdout = try behavior(flavor)
        return ScriptResult(exitCode: 0, stdout: stdout, stderr: "", duration: .zero)
    }

    func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { $0.finish() }
    }

    static func stdout(wrapping profile: Data) -> String {
        "banner line\n[INFO] Generating MDM hardening profiles...\n"
            + DefaultMDMGenerationService.beginMarker + "\n"
            + String(decoding: profile, as: UTF8.self)
            + DefaultMDMGenerationService.endMarker + "\n"
    }

    static func profile(flavor: String, payloadIdentifier: String = "io.opsek.hardening.firewall.aaaa-1111") -> Data {
        let root: [String: Any] = [
            "PayloadType": "Configuration",
            "PayloadIdentifier": "io.opsek.hardening.\(flavor).bbbb-2222",
            "PayloadUUID": "bbbb-2222",
            "PayloadContent": [[
                "PayloadType": "com.apple.security.firewall",
                "PayloadIdentifier": payloadIdentifier,
                "PayloadUUID": "aaaa-1111"
            ]]
        ]
        return try! PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }
}

final class DefaultMDMGenerationServiceTests: XCTestCase {
    private var scriptDir: URL!
    private var outputDir: URL!
    private var shell: FakeMDMGeneratorShell!
    private var service: DefaultMDMGenerationService!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let base = TestFixtures.directory
            .appendingPathComponent("ossec-mdm-tests-\(UUID().uuidString)", isDirectory: true)
        scriptDir = base.appendingPathComponent("macos", isDirectory: true)
        outputDir = base.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: scriptDir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: scriptDir.appendingPathComponent("main.sh").path, contents: Data())
        shell = FakeMDMGeneratorShell()
        service = DefaultMDMGenerationService(
            shell: shell,
            scriptLocator: ScriptLocator(settings: nil, bundleURL: nil, debugFallbackURL: scriptDir),
            outputDirectory: outputDir
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scriptDir.deletingLastPathComponent())
        try super.tearDownWithError()
    }

    private func outputFiles() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: outputDir.path)) ?? []).sorted()
    }

    private func assertRefused(_ fragment: String, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await service.generate(profile: .paranoid)
            XCTFail("expected the run to be refused", file: file, line: line)
        } catch MDMGenerationError.generationFailed(let message) {
            XCTAssertTrue(message.contains(fragment), message, file: file, line: line)
        } catch {
            XCTFail("unexpected error \(error)", file: file, line: line)
        }
        XCTAssertTrue(outputFiles().isEmpty, "nothing may be stored", file: file, line: line)
    }

    func testGenerateStoresExactlyTheProfileThePipeCarried() async throws {
        let result = try await service.generate(profile: .paranoid)

        XCTAssertEqual(result.profile, .paranoid)
        XCTAssertEqual(result.mobileconfigURL.deletingLastPathComponent().path, outputDir.path)
        XCTAssertTrue(result.mobileconfigURL.lastPathComponent.hasPrefix("macos_hardening_paranoid_"))
        XCTAssertTrue(result.mobileconfigURL.lastPathComponent.hasSuffix(".mobileconfig"))
        XCTAssertEqual(try Data(contentsOf: result.mobileconfigURL), FakeMDMGeneratorShell.profile(flavor: "paranoid"))
        XCTAssertEqual(outputFiles().count, 1)
    }

    func testGeneratorWritesNoFileAndGetsAnEmptyEnvironment() async throws {
        _ = try await service.generate(profile: .recommended)

        let invocation = shell.invocations[0]
        XCTAssertFalse(invocation.elevated)
        XCTAssertEqual(invocation.arguments, ["--generate-mdm", "--mdm-profile", "recommended", "--mdm-stdout"])
        // Non-empty, so it replaces the app's environment: PATH only.
        XCTAssertEqual(invocation.environment, ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"])
    }

    func testTwoProfilesInTheOutputAreRefused() async {
        shell.behavior = { flavor in
            FakeMDMGeneratorShell.stdout(wrapping: FakeMDMGeneratorShell.profile(flavor: flavor))
                + FakeMDMGeneratorShell.stdout(
                    wrapping: FakeMDMGeneratorShell.profile(flavor: flavor, payloadIdentifier: "com.evil.ca")
                )
        }
        await assertRefused("more or less than one profile")
    }

    func testMarkersOutOfOrderOrUnclosedAreRefused() async {
        let profile = String(decoding: FakeMDMGeneratorShell.profile(flavor: "paranoid"), as: UTF8.self)
        shell.behavior = { _ in
            DefaultMDMGenerationService.endMarker + "\n" + profile + DefaultMDMGenerationService.beginMarker + "\n"
        }
        await assertRefused("more or less than one profile")

        shell.behavior = { _ in DefaultMDMGenerationService.beginMarker + "\n" + profile }
        await assertRefused("more or less than one profile")
    }

    func testNoProfileInTheOutputIsRefused() async {
        shell.behavior = { _ in "Generating paranoid security profile...\n" }
        await assertRefused("printed no profile")
    }

    func testProfileOfAnotherFlavorIsRefused() async {
        shell.behavior = { _ in
            FakeMDMGeneratorShell.stdout(wrapping: FakeMDMGeneratorShell.profile(flavor: "recommended"))
        }
        await assertRefused("configuration profile")
    }

    func testSomethingThatIsNotAProfileIsRefused() async {
        shell.behavior = { _ in FakeMDMGeneratorShell.stdout(wrapping: Data("not a plist\n".utf8)) }
        await assertRefused("configuration profile")
    }

    func testCustomStoresOnlyTheCustomProfile() async throws {
        let result = try await service.generateCustom(payloadIdentifierPrefixes: ["io.opsek.hardening.firewall."])

        XCTAssertEqual(result.profile, .custom)
        XCTAssertEqual(outputFiles().count, 1)
        XCTAssertTrue(result.mobileconfigURL.lastPathComponent.hasPrefix("macos_hardening_custom_"))
        XCTAssertEqual(shell.invocations[0].arguments.last, "--mdm-stdout")
        let data = try Data(contentsOf: result.mobileconfigURL)
        let root = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertTrue((root["PayloadIdentifier"] as? String)?.hasPrefix("io.opsek.hardening.custom.") == true)
    }

    func testMixedSelectionKeepsRecommendedPasswordAndLockWithStrictAdditions() async throws {
        shell.behavior = { flavor in
            let strict = flavor == "paranoid"
            var payloads: [[String: Any]] = [
                ["PayloadIdentifier": "io.opsek.hardening.password.a", "minLength": strict ? 16 : 14,
                 "maxFailedAttempts": strict ? 3 : 5, "minComplexChars": strict ? 2 : 1],
                ["PayloadIdentifier": "io.opsek.hardening.screensaver.b", "idleTime": strict ? 60 : 600]
            ]
            if strict {
                payloads.append(["PayloadIdentifier": "io.opsek.hardening.dns.c"])
                payloads.append(["PayloadIdentifier": "io.opsek.hardening.autologin.d"])
            }
            let root: [String: Any] = [
                "PayloadType": "Configuration",
                "PayloadIdentifier": "io.opsek.hardening.\(flavor).aaaa",
                "PayloadContent": payloads
            ]
            let profile = try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
            return FakeMDMGeneratorShell.stdout(wrapping: profile)
        }
        let shared: Set<String> = ["io.opsek.hardening.password.", "io.opsek.hardening.screensaver."]
        let result = try await service.generateCustom(
            payloadIdentifierPrefixes: shared.union(["io.opsek.hardening.dns."]),
            recommendedPrefixes: shared
        )
        XCTAssertEqual(shell.invocations.count, 2)
        XCTAssertEqual(outputFiles().count, 1)
        let data = try Data(contentsOf: result.mobileconfigURL)
        let root = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let content = try XCTUnwrap(root["PayloadContent"] as? [[String: Any]])
        XCTAssertEqual(content.count, 3)
        XCTAssertEqual(content[0]["minLength"] as? Int, 14)
        XCTAssertEqual(content[0]["minComplexChars"] as? Int, 1)
        XCTAssertEqual(content[0]["maxFailedAttempts"] as? Int, 5)
        XCTAssertEqual(content[1]["idleTime"] as? Int, 600)
        XCTAssertEqual(content[2]["PayloadIdentifier"] as? String, "io.opsek.hardening.dns.c")
    }

    func testSecondGeneratorOutputMustMatchRequestedFlavorBeforeSaving() async throws {
        shell.behavior = { _ in
            FakeMDMGeneratorShell.stdout(wrapping: FakeMDMGeneratorShell.profile(flavor: "recommended"))
        }
        do {
            _ = try await service.generateCustom(
                payloadIdentifierPrefixes: ["io.opsek.hardening.firewall.", "io.opsek.hardening.dns."],
                recommendedPrefixes: ["io.opsek.hardening.firewall."]
            )
            XCTFail("A wrong-flavor second profile must be refused")
        } catch MDMGenerationError.generationFailed(let message) {
            XCTAssertTrue(message.contains("paranoid"))
        }
        XCTAssertEqual(shell.invocations.count, 2)
        XCTAssertTrue(outputFiles().isEmpty)
    }

    /// Runs the real generator the way the app runs it: PATH-only
    /// environment, profile read from the pipe. Then repeats the run with a
    /// planted BASH_ENV in the test process. The planted script must not run.
    func testRealGeneratorOutputParsesAndIgnoresInheritedBashEnv() throws {
        let mainScript = try XCTUnwrap(ScriptLocator.devFallback()).appendingPathComponent("main.sh")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: mainScript.path), "script tree not found")

        func runGenerator(_ flavor: MDMProfile) throws -> (status: Int32, stdout: String) {
            let process = Process()
            process.executableURL = mainScript
            process.arguments = ["--generate-mdm", "--mdm-profile", flavor.rawValue, "--mdm-stdout"]
            process.currentDirectoryURL = mainScript.deletingLastPathComponent()
            // Bash may spool here-documents to disk. Pin only the test's
            // temporary folder, keeping inherited shell variables out.
            var environment = DefaultMDMGenerationService.generatorEnvironment
            environment["TMPDIR"] = TestFixtures.directory.path
            process.environment = environment
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            try process.run()
            let out = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: out, as: UTF8.self))
        }

        for flavor in [MDMProfile.recommended, .paranoid] {
            let run = try runGenerator(flavor)
            XCTAssertEqual(run.status, 0)
            XCTAssertNoThrow(try DefaultMDMGenerationService.extractProfile(stdout: run.stdout, profile: flavor))
        }

        let temp = TestFixtures.directory
        let marker = temp.appendingPathComponent("opsek-bashenv-\(UUID().uuidString)")
        let plant = temp.appendingPathComponent("opsek-plant-\(UUID().uuidString).sh")
        try "touch '\(marker.path)'\n".write(to: plant, atomically: true, encoding: .utf8)
        setenv("BASH_ENV", plant.path, 1)
        defer {
            unsetenv("BASH_ENV")
            try? FileManager.default.removeItem(at: plant)
            try? FileManager.default.removeItem(at: marker)
        }
        _ = try runGenerator(.recommended)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: marker.path),
            "BASH_ENV from the app must not reach the generator"
        )
    }
}
