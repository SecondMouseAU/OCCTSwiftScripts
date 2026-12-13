// RunWorkspaceLock.swift: the cross-process lock `occtkit run` holds while it uses the shared
// workspace and output directory (#154). Compiled out on WASI, which has no processes or `flock`.

#if !os(WASI)
    import Foundation
    import ScriptHarness

    #if canImport(Darwin)
        import Darwin
    #elseif canImport(Glibc)
        import Glibc
    #endif

    /// An exclusive `flock` on a file, which the kernel drops when the process ends.
    enum RunWorkspaceLock {
        /// Hands the holder's token to its script, so an `occtkit run` the script starts does not
        /// wait for its own ancestor.
        static let tokenEnvironmentKey = "OCCTKIT_RUN_LOCK_TOKEN"

        /// Runs `body` while holding the lock at `url`, first waiting for any unrelated holder.
        static func withLock<T>(
            at url: URL, _ body: (_ descriptor: Int32, _ token: String) throws -> T
        ) throws -> T {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Close-on-exec: a script that outlives a killed occtkit must not keep the lock.
            let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
            guard descriptor >= 0 else { throw failure("open", url) }
            defer { close(descriptor) }

            if flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
                guard errno == EWOULDBLOCK else { throw failure("lock", url) }
                // The holder writes its token into the file. A matching one means the holder is
                // waiting for this process, so waiting for the holder would deadlock.
                if let inherited = ProcessInfo.processInfo.environment[tokenEnvironmentKey],
                    inherited == (try? String(contentsOf: url, encoding: .utf8))
                {
                    return try body(descriptor, inherited)
                }
                FileHandle.standardError.write(
                    Data("Waiting for another occtkit run to finish (lock: \(url.path))\n".utf8))
                while flock(descriptor, LOCK_EX) != 0 {
                    guard errno == EINTR else { throw failure("lock", url) }
                }
            }

            let token = UUID().uuidString
            // Written in place: replacing the file would leave waiters locking the old one.
            let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
            try file.truncate(atOffset: 0)
            try file.write(contentsOf: Data(token.utf8))
            return try body(descriptor, token)
        }

        private static func failure(_ action: String, _ url: URL) -> ScriptError {
            let reason = String(cString: strerror(errno))
            return .message("Cannot \(action) \(url.path): \(reason)")
        }
    }
#endif
