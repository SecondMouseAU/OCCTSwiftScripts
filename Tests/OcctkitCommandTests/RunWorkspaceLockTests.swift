// RunWorkspaceLockTests.swift
// OcctkitCommandTests
//
// `occtkit run` has one workspace and one default output directory per user account, so two
// overlapping runs could build, run or copy out each other's work (#154). The deprecated
// `occtrunner` uses both too (#158). These tests overlap real `occtkit run` and `occtrunner`
// processes. Each test gets a throwaway home directory and a stand-in ScriptHarness package with
// no dependencies, so neither the real runner cache nor OCCTSwift is involved.

import Foundation
import RunLock
import ScriptHarness
import Testing

@Suite("run workspace lock: occtkit run and occtrunner (#154, #158)", .serialized)
struct RunWorkspaceLockTests {

    @Test("a run that starts while another is building cannot swap the script it builds")
    func overlapDuringBuild() async throws {
        let sandbox = try await RunSandbox(manifestGate: "finish-build")
        defer { sandbox.remove() }

        let first = try sandbox.run("first", script: sandbox.script("first"))
        try await sandbox.wait("the first run to reach the build") {
            sandbox.workspaceScript.contains("marker-first")
        }
        // A second checkout path, so a manifest rewrite by the second run would show.
        let second = try sandbox.run(
            "second", script: sandbox.script("second"),
            environment: ["OCCTKIT_SCRIPTS_PATH": try sandbox.packageAlias("SecondCheckout")])
        try await sandbox.wait("the second run to queue or overwrite the script") {
            second.isWaitingForLock || sandbox.workspaceScript.contains("marker-second")
        }
        #expect(
            !sandbox.read("home/.occtswift-scripts/runner-cache/workspace/Package.swift")
                .contains("SecondCheckout"))
        try sandbox.touch("finish-build")

        try await sandbox.expectSuccess(first)
        try await sandbox.expectSuccess(second)
        #expect(sandbox.read("out-first/marker.txt") == "marker-first")
        #expect(sandbox.read("out-second/marker.txt") == "marker-second")
    }

    @Test("a run that starts while another's script is running cannot replace its outputs")
    func overlapDuringScript() async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }

        let first = try sandbox.run(
            "first", script: sandbox.script("first", waitingFor: "release-first"))
        try await sandbox.wait("the first script to start") { sandbox.exists("first-started") }
        let second = try sandbox.run("second", script: sandbox.script("second"))
        try await sandbox.wait("the second run to queue or finish") {
            second.isWaitingForLock || !second.isRunning
        }
        // Reusing the path while the second run is queued must not change what it runs.
        _ = try sandbox.script("rewritten", savedAs: "second")
        try sandbox.touch("release-first")

        try await sandbox.expectSuccess(first)
        try await sandbox.expectSuccess(second)
        #expect(sandbox.read("out-first/marker.txt") == "marker-first")
        #expect(sandbox.read("out-second/marker.txt") == "marker-second")
    }

    @Test("the lock is held until --output has been copied", arguments: Runner.allCases)
    func lockCoversOutputCopy(_ runner: Runner) async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }

        // Enough files that copying them takes far longer than a queued flock takes to wake.
        let run = try sandbox.run(
            "first",
            script: sandbox.script("first", extraOutputs: 3000, waitingFor: "release-first"),
            with: runner)
        try await sandbox.wait("the script to start") { sandbox.exists("first-started") }
        // Paths first: `async let` evaluates its arguments in the child task.
        let output = sandbox.path("out-first")
        let lock = sandbox.path("home/.occtswift-scripts/runner-cache/workspace.lock")
        async let copied = entryCount(of: output, onceFree: lock)
        try await Task.sleep(for: .milliseconds(500))
        try sandbox.touch("release-first")

        let count = await copied
        #expect(count == 3001)
        try await sandbox.expectSuccess(run)
    }

    @Test("run --serve releases the lock after each request")
    func serveReleasesBetweenRequests() async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }

        let server = try sandbox.start("server", arguments: ["run", "--serve"])
        try server.send(["args": [try sandbox.script("served")]])
        try await sandbox.wait("the served request to be answered") {
            server.log.contains("\"ok\":") || !server.isRunning
        }
        #expect(server.log.contains("\"ok\":true"), "\(server.log)")

        let other = try sandbox.run("other", script: sandbox.script("other"))
        try await sandbox.expectSuccess(other)
        #expect(server.isRunning)
    }

    @Test("a killed run leaves no lock behind, even while its script is still running")
    func killedRunReleases() async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }

        let first = try sandbox.run(
            "first", script: sandbox.script("first", waitingFor: "release-first"))
        try await sandbox.wait("the first script to start") { sandbox.exists("first-started") }
        first.kill()
        try await sandbox.wait("the first run to die") { !first.isRunning }

        let second = try sandbox.run("second", script: sandbox.script("second"))
        try await sandbox.expectSuccess(second)
        #expect(sandbox.read("out-second/marker.txt") == "marker-second")
        // The premise: the killed run's script was still alive for all of the second run.
        #expect(!sandbox.exists("first-finished"))
        try sandbox.touch("release-first")
        try await sandbox.wait("the orphaned script to exit") { sandbox.exists("first-finished") }
    }

    @Test(
        "a script that starts a run does not wait for its own run's lock",
        arguments: [
            (Runner.occtkit, Runner.occtkit), (.occtrunner, .occtkit), (.occtkit, .occtrunner),
        ])
    func nestedRun(outer outerRunner: Runner, inner: Runner) async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }

        let outer = try sandbox.run(
            "outer",
            script: sandbox.nestingScript(inner: try sandbox.script("inner"), with: inner),
            with: outerRunner)
        try await sandbox.expectSuccess(outer)
        #expect(sandbox.read("inner-status") == "0", "\(sandbox.read("inner.log"))")
    }

    @Test("the lock is exclusive and close-on-exec while held, and released on return or throw")
    func lockDescriptor() throws {
        let dir = try VerbHarness.makeTempDir("lock")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("missing-dir/workspace.lock")

        try RunWorkspaceLock.withLock(at: url) { descriptor in
            #expect(fcntl(descriptor, F_GETFD) & FD_CLOEXEC != 0)
            #expect(!isFree(lockAt: url.path))
        }
        // `require`: taking a leaked lock again would hang the test process instead of failing.
        try #require(isFree(lockAt: url.path))
        #expect(throws: ScriptError.self) {
            try RunWorkspaceLock.withLock(at: url) { _ in throw ScriptError.message("boom") }
        }
        #expect(isFree(lockAt: url.path))
    }
}

// MARK: - Sandbox

/// The two commands that use the run workspace, named for their built products.
enum Runner: String, CaseIterable {
    case occtkit
    case occtrunner = "OCCTRunner"

    var executable: URL {
        Bundle(for: BuildProductsMarker.self).bundleURL
            .deletingLastPathComponent()
            .appendingPathComponent(rawValue)
    }

    /// The arguments that run `script`.
    func arguments(running script: String) -> [String] {
        self == .occtkit ? ["run", script] : [script]
    }
}

/// Locates the build products directory, where `swift test` puts the executables.
private final class BuildProductsMarker {}

private struct WaitTimedOut: Error {
    let what: String
}

/// Whether the lock at `path` could be taken now.
func isFree(lockAt path: String) -> Bool {
    let descriptor = open(path, O_RDWR)
    defer { close(descriptor) }
    return flock(descriptor, LOCK_EX | LOCK_NB) == 0
}

/// Queues on the run lock and counts the entries of `directory` the moment it is granted.
private func entryCount(of directory: String, onceFree lock: String) async -> Int {
    await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
            let descriptor = open(lock, O_RDWR)
            defer { close(descriptor) }
            guard flock(descriptor, LOCK_EX) == 0 else {
                return continuation.resume(returning: -1)
            }
            let names = try? FileManager.default.contentsOfDirectory(atPath: directory)
            continuation.resume(returning: names?.count ?? 0)
        }
    }
}

/// One run process, with stdout and stderr collected in one log file.
final class Child {
    private let process = Process()
    private let input = Pipe()
    private let logURL: URL

    init(runner: Runner, arguments: [String], environment: [String: String], logURL: URL) throws {
        self.logURL = logURL
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: logURL)
        process.executableURL = runner.executable
        process.arguments = arguments
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        try process.run()
    }

    var isRunning: Bool { process.isRunning }
    var status: Int32 { process.terminationStatus }
    var log: String { (try? String(contentsOf: logURL, encoding: .utf8)) ?? "" }
    var isWaitingForLock: Bool { log.contains("Waiting for another occtkit run") }

    /// Writes one `--serve` request line.
    func send(_ request: [String: [String]]) throws {
        var line = try JSONSerialization.data(withJSONObject: request)
        line.append(0x0A)
        try input.fileHandleForWriting.write(contentsOf: line)
    }

    func kill() {
        if process.isRunning { _ = Foundation.kill(process.processIdentifier, SIGKILL) }
    }
}

/// A throwaway home directory, a stand-in ScriptHarness package, and the runs started in them.
final class RunSandbox {
    private let root: URL
    private var children: [Child] = []

    /// - Parameter manifestGate: When given, the stand-in package's manifest blocks until that
    ///   file exists, which holds `swift build` after `occtkit run` has written the script.
    /// - Throws: If the sandbox cannot be written, or the home override does not take effect.
    init(manifestGate: String? = nil) async throws {
        root = try VerbHarness.makeTempDir("runlock").resolvingSymlinksInPath()
        let sources = root.appendingPathComponent("FakeScripts/Sources")
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("home"), withIntermediateDirectories: true)
        // Every wait loop ends when this goes, so a failed test leaves nothing polling.
        try write("", to: "alive")
        let wait = manifestGate.map(waitLoop(for:)) ?? ""
        try write(
            """
            // swift-tools-version: 6.0
            import Darwin
            import PackageDescription

            \(wait)
            let package = Package(
                name: "FakeScripts",
                products: [.library(name: "ScriptHarness", targets: ["ScriptHarness"])],
                targets: [.target(name: "ScriptHarness", path: "Sources")]
            )
            """, to: "FakeScripts/Package.swift")
        try write("// Stand-in for the ScriptHarness product.\n", to: "FakeScripts/Sources/S.swift")
        try writeWorkspaceManifest()
        try await requireIsolatedHome()
    }

    /// Points the workspace at the stand-in package. `occtrunner` keeps a manifest it finds, and
    /// without one it would fetch the published package; `occtkit run` writes its own over this.
    private func writeWorkspaceManifest() throws {
        let workspace = "home/.occtswift-scripts/runner-cache/workspace"
        try FileManager.default.createDirectory(
            atPath: path(workspace), withIntermediateDirectories: true)
        try write(
            """
            // swift-tools-version: 6.0
            import PackageDescription

            let package = Package(
                name: "OCCTSwiftUserScript",
                platforms: [.macOS(.v15)],
                dependencies: [.package(path: \(literal(path("FakeScripts"))))],
                targets: [
                    .executableTarget(
                        name: "Script",
                        dependencies: [.product(name: "ScriptHarness", package: "FakeScripts")],
                        path: "Sources/Script")
                ]
            )
            """, to: "\(workspace)/Package.swift")
    }

    private var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        // Foundation ignores $HOME on macOS; CFFIXED_USER_HOME is what moves the home directory.
        environment["CFFIXED_USER_HOME"] = path("home")
        environment["HOME"] = path("home")
        environment["OCCTKIT_SCRIPTS_PATH"] = path("FakeScripts")
        // Shared by every run here, as the default output directory is for a real account. It is
        // that directory, because `occtrunner --output` copies from it whatever this says.
        environment["OCCTSWIFT_OUTPUT_DIR"] = path("home/.occtswift-scripts/output")
        return environment
    }

    /// Refuses to go on unless a child process sees the throwaway home, because the alternative
    /// is writing into the developer's real runner cache.
    private func requireIsolatedHome() async throws {
        try write(
            "import Foundation\nprint(FileManager.default.homeDirectoryForCurrentUser.path)\n",
            to: "probe.swift")
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
        process.arguments = [path("probe.swift")]
        process.environment = environment
        process.standardOutput = output
        try process.run()
        try await wait("the home directory probe") { !process.isRunning }
        let printed = String(
            decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        try #require(
            URL(fileURLWithPath: printed).resolvingSymlinksInPath().path
                == URL(fileURLWithPath: path("home")).resolvingSymlinksInPath().path,
            "the home directory was not redirected, got \(printed)")
    }

    // MARK: Files

    func path(_ name: String) -> String { root.appendingPathComponent(name).path }

    private func write(_ text: String, to name: String) throws {
        try Data(text.utf8).write(to: root.appendingPathComponent(name))
    }

    func read(_ name: String) -> String {
        (try? String(contentsOfFile: path(name), encoding: .utf8)) ?? ""
    }

    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: path(name)) }

    func touch(_ name: String) throws { try write("", to: name) }

    /// A second path to the stand-in package, which changes the workspace manifest.
    func packageAlias(_ name: String) throws -> String {
        try FileManager.default.createSymbolicLink(
            atPath: path(name), withDestinationPath: path("FakeScripts"))
        return path(name)
    }

    // MARK: Scripts

    /// Swift source that polls for a file until it appears or the sandbox is removed.
    private func waitLoop(for name: String) -> String {
        """
        var polls = 0
        while access(\(literal(path(name))), F_OK) != 0
            && access(\(literal(path("alive"))), F_OK) == 0 && polls < 6000
        {
            usleep(100_000)
            polls += 1
        }
        """
    }

    private func literal(_ text: String) -> String { "#\"\(text)\"#" }

    /// A script that writes `marker-<name>` into the output directory, then optionally waits.
    func script(
        _ name: String, savedAs file: String? = nil, extraOutputs: Int = 0,
        waitingFor gate: String? = nil
    ) throws -> String {
        var source = """
            import Darwin

            func save(_ text: String, to path: String) {
                guard let file = fopen(path, "w") else { return }
                fputs(text, file)
                fclose(file)
            }

            let output = String(cString: getenv("OCCTSWIFT_OUTPUT_DIR")!)
            mkdir(output, 0o755)
            save("marker-\(name)", to: output + "/marker.txt")
            for index in 0..<\(extraOutputs) { save("", to: output + "/extra-\\(index)") }

            """
        if let gate {
            source += """
                save("", to: \(literal(path(name + "-started"))))
                \(waitLoop(for: gate))
                save("", to: \(literal(path(name + "-finished"))))

                """
        }
        try write(source, to: "\(file ?? name).swift")
        return path("\(file ?? name).swift")
    }

    /// A script that runs `inner` with `runner` and records how that ended.
    func nestingScript(inner: String, with runner: Runner) throws -> String {
        let arguments = runner.arguments(running: inner).map { literal($0) }
        try write(
            """
            import Foundation

            let log = URL(fileURLWithPath: \(literal(path("inner.log"))))
            FileManager.default.createFile(atPath: log.path, contents: nil)
            let child = Process()
            child.executableURL = URL(fileURLWithPath: \(literal(runner.executable.path)))
            child.arguments = [\(arguments.joined(separator: ", "))]
            child.standardError = try FileHandle(forWritingTo: log)
            try child.run()
            var polls = 0
            while child.isRunning && polls < 3000 {
                Thread.sleep(forTimeInterval: 0.1)
                polls += 1
            }
            let status = child.isRunning ? "hung" : String(child.terminationStatus)
            if child.isRunning { child.terminate() }
            try Data(status.utf8).write(
                to: URL(fileURLWithPath: \(literal(path("inner-status")))))

            """, to: "outer.swift")
        return path("outer.swift")
    }

    // MARK: Runs

    func start(
        _ name: String, runner: Runner = .occtkit, arguments: [String],
        environment overrides: [String: String] = [:]
    ) throws -> Child {
        let child = try Child(
            runner: runner,
            arguments: arguments,
            environment: environment.merging(overrides) { _, override in override },
            logURL: root.appendingPathComponent("\(name).log"))
        children.append(child)
        return child
    }

    /// Runs `script`, copying the outputs to `out-<name>`.
    func run(
        _ name: String, script: String, with runner: Runner = .occtkit,
        environment: [String: String] = [:]
    ) throws -> Child {
        try start(
            name, runner: runner,
            arguments: runner.arguments(running: script) + ["--output", path("out-\(name)")],
            environment: environment)
    }

    /// The script the workspace would build now.
    var workspaceScript: String {
        read("home/.occtswift-scripts/runner-cache/workspace/Sources/Script/main.swift")
    }

    func wait(_ what: String, until condition: () -> Bool) async throws {
        // Generous: a cold `swift build` on a loaded CI runner takes minutes.
        let deadline = ContinuousClock.now + .seconds(600)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("timed out waiting for \(what)\n\(children.map(\.log))")
                throw WaitTimedOut(what: what)
            }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func expectSuccess(_ child: Child) async throws {
        try await wait("a run to exit") { !child.isRunning }
        #expect(child.status == 0, "\(child.log)")
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: path("alive"))
        for child in children { child.kill() }
        try? FileManager.default.removeItem(at: root)
    }
}
