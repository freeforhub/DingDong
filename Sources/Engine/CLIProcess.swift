import Foundation

struct CLIProcess {
    let name: String
    let path: String
    // Run outside every project. Keep the server's stdin open until the RPC returns.
    func run(_ args: [String], input: String = "", rpc: Bool = false) throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: path) else { throw Issue("未找到 \(name) CLI") }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let process = Process()
        let source = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.currentDirectoryURL = dir
        var env = ProcessInfo.processInfo.environment
        for key in [
            "OPENAI_API_KEY", "CODEX_API_KEY", "OPENAI_BASE_URL", "CODEX_THREAD_ID",
            "CODEX_INTERNAL_ORIGINATOR_OVERRIDE",
        ] {
            env.removeValue(forKey: key)
        }
        if name == "Antigravity" {
            for key in ["GEMINI_API_KEY", "GOOGLE_API_KEY", "GOOGLE_APPLICATION_CREDENTIALS"] {
                env.removeValue(forKey: key)
            }
            env["NO_COLOR"] = "1"
        }
        env["PATH"] =
            URL(fileURLWithPath: path).deletingLastPathComponent().path
            + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        process.environment = env
        process.standardInput = source
        process.standardOutput = output
        process.standardError = args.first == "login" ? output : FileHandle.nullDevice
        try process.run()
        let timer = DispatchSource.makeTimerSource()
        timer.schedule(
            deadline: .now() + ((args.first == "exec" || args.contains("-p")) ? 90 : 15), repeating: 2)
        timer.setEventHandler { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        timer.resume()
        defer {
            try? source.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            timer.cancel()
        }
        try source.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        if !rpc { try source.fileHandleForWriting.close() }
        var buffer = Data()
        while true {
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            if rpc {
                while let i = buffer.firstIndex(of: 10) {
                    let line = Data(buffer[..<i])
                    buffer.removeSubrange(...i)
                    if let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                        obj["id"] as? Int == 2
                    {
                        return line
                    }
                }
            }
            if buffer.count > 2_000_000 { throw Issue("CLI 输出异常") }
        }
        process.waitUntilExit()
        guard !rpc, process.terminationStatus == 0 else {
            throw Issue(process.terminationReason == .uncaughtSignal ? "CLI 被中断或超时" : "CLI 执行失败，请检查登录、网络和版本")
        }
        return buffer
    }

}
