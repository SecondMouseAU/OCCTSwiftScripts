// RunWorkspaceLockTests+OCCTRunner.swift
// OcctkitCommandTests
//
// The deprecated `occtrunner` overlapping `occtkit run` in the workspace they share (#158).

import Foundation
import Testing

extension RunWorkspaceLockTests {

    @Test("occtrunner waits while occtkit run is building, and builds its own script")
    func runnerQueuesBehindBuildingRun() async throws {
        let sandbox = try await RunSandbox(manifestGate: "finish-build")
        defer { sandbox.remove() }

        let first = try sandbox.run("first", script: sandbox.script("first"))
        try await sandbox.wait("the first run to reach the build") {
            sandbox.workspaceScript.contains("marker-first")
        }
        let second = try sandbox.run(
            "second", script: sandbox.script("second"), with: .occtrunner)
        try await sandbox.wait("occtrunner to queue or overwrite the script") {
            second.isWaitingForLock || sandbox.workspaceScript.contains("marker-second")
        }
        // Reusing the path while occtrunner is queued must not change what it runs.
        _ = try sandbox.script("rewritten", savedAs: "second")
        try sandbox.touch("finish-build")

        try await sandbox.expectSuccess(first)
        try await sandbox.expectSuccess(second)
        #expect(sandbox.read("out-first/marker.txt") == "marker-first")
        #expect(sandbox.read("out-second/marker.txt") == "marker-second")
    }

    @Test("occtkit run waits while occtrunner's script is running, and cannot replace its outputs")
    func runQueuesBehindRunner() async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }

        let first = try sandbox.run(
            "first", script: sandbox.script("first", waitingFor: "release-first"),
            with: .occtrunner)
        try await sandbox.wait("the first script to start") { sandbox.exists("first-started") }
        let second = try sandbox.run("second", script: sandbox.script("second"))
        try await sandbox.wait("the second run to queue or finish") {
            second.isWaitingForLock || !second.isRunning
        }
        try sandbox.touch("release-first")

        try await sandbox.expectSuccess(first)
        try await sandbox.expectSuccess(second)
        #expect(sandbox.read("out-first/marker.txt") == "marker-first")
        #expect(sandbox.read("out-second/marker.txt") == "marker-second")
    }

    @Test(
        "a failed occtrunner exits with the failure's status and leaves the lock free",
        arguments: RunnerFailure.allCases)
    func failedRunnerReleases(_ failure: RunnerFailure) async throws {
        let sandbox = try await RunSandbox()
        defer { sandbox.remove() }
        let script = sandbox.path("failing.swift")
        try Data(failure.script.utf8).write(to: URL(fileURLWithPath: script))
        if let manifest = failure.workspaceManifest {
            let workspace = "home/.occtswift-scripts/runner-cache/workspace"
            try Data(manifest.utf8).write(
                to: URL(fileURLWithPath: sandbox.path("\(workspace)/Package.swift")))
        }

        let run = try sandbox.run("failing", script: script, with: .occtrunner)
        try await sandbox.wait("occtrunner to exit") { !run.isRunning }

        #expect(run.status == failure.status, "\(run.log.suffix(2000))")
        if failure == .build {
            // The premise: what came through the pipe, which is all that follows this heading,
            // is more than the 64 KiB a pipe holds. The log as a whole also has stdout in it.
            let heading = try #require(run.log.range(of: "Build failed:\n"))
            #expect(run.log[heading.upperBound...].utf8.count > 1 << 16)
        }
        #expect(isFree(lockAt: sandbox.path("home/.occtswift-scripts/runner-cache/workspace.lock")))
    }
}

/// The two ways `occtrunner` calls `exit()` while it holds the lock.
enum RunnerFailure: CaseIterable {
    case build
    case script

    var script: String { self == .build ? "" : "import Darwin\nexit(3)\n" }

    /// The workspace manifest to plant for this failure, if any.
    ///
    /// For `.build` it has enough errors to fill the pipe the build's stderr is read through. It
    /// is the manifest and not the script that is broken, because SwiftPM writes manifest errors
    /// to stderr under either build system, but the script's compile errors to stdout under the
    /// native one.
    var workspaceManifest: String? {
        guard self == .build else { return nil }
        let errors = (0..<500).map { "let wrong\($0): Int = \"\"" }.joined(separator: "\n")
        return "// swift-tools-version: 6.0\nimport PackageDescription\n\(errors)\n"
    }

    var status: Int32 { self == .build ? 1 : 3 }
}
