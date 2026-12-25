import ClaudeMacKit
import Darwin
import Foundation

/// Finds the three commands and runs them. An app opened from Finder has a bare
/// PATH, so both are spelled out here.
enum Tools {
    static let names = ["zconvert", "zdoconvert", "zmedia"]
    static var home: String { NSHomeDirectory() }

    /// Where a command may be. `MAC_CONVERT_BIN` puts one folder first, for tests.
    static var folders: [String] {
        var all = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
        if let first = getenv("MAC_CONVERT_BIN").map({ String(cString: $0) }), !first.isEmpty { all = [first] }
        return all
    }

    static func path(_ name: String) -> String? {
        folders.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = ["/opt/homebrew/bin", home + "/.local/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")
        env["HOME"] = home
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        env["NO_COLOR"] = "1"
        return env
    }

    /// What the commands on this Mac can do, and a short line for each that cannot be asked.
    static func load() -> (catalog: Catalog, problems: [String: String]) {
        var found: [String: Capabilities] = [:], problems: [String: String] = [:]
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: names.count) { i in
            let name = names[i]
            var said: String?, caps: Capabilities?
            if let exe = path(name) {
                let a = KitCommand.run(exe, ["--capabilities"], limit: 60, environment: environment)
                if !a.ok {
                    said = a.timedOut ? "No answer" : "Could not be asked"
                } else if let c = try? JSONDecoder().decode(Capabilities.self, from: a.out) {
                    if c.shape == knownShape { caps = c } else { said = "Newer than this app" }
                } else {
                    said = "Answer not understood"
                }
            } else {
                said = "Not installed"
            }
            lock.lock()
            found[name] = caps
            problems[name] = said
            lock.unlock()
        }
        return (Catalog(tools: names.compactMap { found[$0] }), problems)
    }

    /// The line that puts the commands on this Mac.
    static var installLine: String { home + "/Code/Claude/its-my-config/shell/zcmd/zcmd install" }
}

/// One run of a command in a process group of its own, so stopping it stops
/// everything it started (uv, pandoc, ffmpeg) and each gets to clean up.
final class Job: @unchecked Sendable {
    private let lock = NSLock()
    private var group: pid_t = 0
    private var stopped = false

    struct Result: Sendable {
        var status: Int32 = -1
        var out = Data(), err = Data()
        var stopped = false
    }

    var wasStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }

    /// Asks it to stop, and makes it after five seconds.
    func stop() {
        lock.lock()
        stopped = true
        let now = group
        lock.unlock()
        guard now > 0 else { return }
        killpg(now, SIGTERM)
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            if self.group == now { killpg(now, SIGKILL) }
        }
    }

    /// Runs to the end. Not for the main thread.
    func run(_ exe: String, _ args: [String], in folder: String, environment: [String: String]) -> Result {
        var result = Result()
        let out = Pipe(), err = Pipe()
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, out.fileHandleForWriting.fileDescriptor, 1)
        posix_spawn_file_actions_adddup2(&actions, err.fileHandleForWriting.fileDescriptor, 2)
        posix_spawn_file_actions_addchdir_np(&actions, folder)
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF))
        posix_spawnattr_setpgroup(&attr, 0)
        // A background thread has most signals blocked and a child inherits that,
        // so without these two Stop would be sent and never heard.
        var none = sigset_t(), all = sigset_t()
        sigemptyset(&none)
        sigfillset(&all)
        posix_spawnattr_setsigmask(&attr, &none)
        posix_spawnattr_setsigdefault(&attr, &all)
        let argv = ([exe] + args).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }

        lock.lock()
        if stopped { lock.unlock(); result.stopped = true; return result }
        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, exe, &actions, &attr, argv, envp)
        if spawned == 0 { group = pid }
        lock.unlock()
        try? out.fileHandleForWriting.close()
        try? err.fileHandleForWriting.close()
        guard spawned == 0 else {
            result.err = Data(String(cString: strerror(spawned)).utf8)
            return result
        }

        let both = DispatchGroup()
        var errors = Data()
        DispatchQueue.global().async(group: both) { errors = err.fileHandleForReading.readDataToEndOfFile() }
        result.out = out.fileHandleForReading.readDataToEndOfFile()
        both.wait()
        result.err = errors
        var raw: Int32 = 0
        while waitpid(pid, &raw, 0) == -1 && errno == EINTR {}
        lock.lock()
        group = 0
        result.stopped = stopped
        lock.unlock()
        result.status = (raw & 0x7f) == 0 ? (raw >> 8) & 0xff : 128 + (raw & 0x7f)
        return result
    }
}

/// One file put through one command.
enum Run {
    static func refusalFromNothing(_ stderr: Data) -> Refusal {
        let last = String(decoding: stderr, as: UTF8.self).split(separator: "\n").last.map(String.init) ?? "No answer"
        return Refusal(code: "failed", message: last)
    }

    /// Asks the command what it would do, or does it. The working folder is the
    /// input's, where a document's pictures are.
    static func once(tool: String, args: [String], input: URL, dry: Bool = false, job: Job = Job()) -> (answer: Answer, stopped: Bool) {
        guard let exe = Tools.path(tool) else { return (.refused(Refusal(code: "missing", message: "\(tool) is not installed")), false) }
        let result = job.run(exe, args + (dry ? ["--dry-run", "--json"] : ["--json"]), in: input.deletingLastPathComponent().path,
                             environment: Tools.environment)
        return (Answer.read(result.out) ?? .refused(refusalFromNothing(result.err)), result.stopped)
    }
}
