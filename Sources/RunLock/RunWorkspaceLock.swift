// RunWorkspaceLock.swift: the cross-process lock a run holds while it uses the shared workspace
// and output directory, taken by `occtkit run` (#154) and the deprecated `occtrunner` (#158). It
// is its own target, with no dependencies, so that `occtrunner` can use it without linking
// OCCTSwift. Compiled out on WASI, which has no processes or `flock`.

#if !os(WASI)
    import Darwin
    import Foundation

    /// An exclusive `flock` on a file, which the kernel drops when the process ends.
    package enum RunWorkspaceLock {
        /// Why the lock file could not be opened or locked. `ScriptError` would fit, but it is in
        /// ScriptHarness, which depends on OCCTSwift.
        package struct Failure: LocalizedError {
            package let errorDescription: String?
        }

        /// The lock file for the runner cache at `cacheDirectory`.
        ///
        /// It is beside the workspace, not inside it, so deleting the workspace keeps the lock.
        /// OCCTMCP holds its own `occtmcp-run.lock` around `occtkit run`, so that name must not be
        /// reused.
        package static func url(inCacheDirectory cacheDirectory: URL) -> URL {
            cacheDirectory.appendingPathComponent("workspace.lock")
        }

        /// Runs `body` while holding the lock at `url`, first waiting for any unrelated holder.
        package static func withLock<T>(
            at url: URL, _ body: (_ descriptor: Int32) throws -> T
        ) throws -> T {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Close-on-exec: a script that outlives a killed run must not keep the lock.
            let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
            guard descriptor >= 0 else { throw failure("open", url) }
            defer { close(descriptor) }

            if flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
                guard errno == EWOULDBLOCK else { throw failure("lock", url) }
                // The holder writes its process ID into the file. An ancestor that holds the lock
                // is waiting for this process (a script that starts a run), so go ahead.
                if let text = try? String(contentsOf: url, encoding: .utf8),
                    let holder = pid_t(text), isAncestor(holder)
                {
                    return try body(descriptor)
                }
                FileHandle.standardError.write(
                    Data("Waiting for another occtkit run to finish (lock: \(url.path))\n".utf8))
                while flock(descriptor, LOCK_EX) != 0 {
                    guard errno == EINTR else { throw failure("lock", url) }
                }
            }

            // Written in place: replacing the file would leave waiters locking the old one.
            let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
            try file.truncate(atOffset: 0)
            try file.write(contentsOf: Data(String(getpid()).utf8))
            return try body(descriptor)
        }

        /// Whether `pid` is this process's parent, grandparent, and so on.
        private static func isAncestor(_ pid: pid_t) -> Bool {
            var current = getppid()
            while current > 1 {
                if current == pid { return true }
                var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, current]
                var info = kinfo_proc()
                var size = MemoryLayout<kinfo_proc>.stride
                guard sysctl(&query, UInt32(query.count), &info, &size, nil, 0) == 0, size > 0
                else { return false }
                current = info.kp_eproc.e_ppid
            }
            return false
        }

        private static func failure(_ action: String, _ url: URL) -> Failure {
            let reason = String(cString: strerror(errno))
            return Failure(errorDescription: "Cannot \(action) \(url.path): \(reason)")
        }
    }
#endif
