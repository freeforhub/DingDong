import Foundation

struct CLIProcess {
    let name: String
    let path: String
    // Run outside every project. Keep the server's stdin open until the RPC returns.
    func run(_ args: [String], input: String = "", rpc: Bool = false, finalMessage: Bool = false) throws
        -> Data
    {
        guard FileManager.default.isExecutableFile(atPath: path) else { throw Issue("未找到 \(name) CLI") }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let process = Process()
        let source = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        let resultFile = dir.appendingPathComponent("reply.txt")
        process.arguments = args + (finalMessage ? ["--output-last-message", resultFile.path] : [])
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
        // Keep diagnostics separate from the reply. An unlinked file avoids pipe deadlocks.
        let diagnosticURL = dir.appendingPathComponent("stderr")
        guard fm.createFile(atPath: diagnosticURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else {
            throw Issue("无法创建临时诊断文件")
        }
        let diagnostic = try FileHandle(forUpdating: diagnosticURL)
        defer { try? diagnostic.close() }
        try fm.removeItem(at: diagnosticURL)
        process.standardError = args.first == "login" ? output : diagnostic
        try process.run()
        let timer = DispatchSource.makeTimerSource()
        let sending = args.first == "exec" || args.contains("-p")
        let timeout = sending ? 90 : (args.first == "usage" ? 45 : 15)
        let deadline = DispatchTime.now() + .seconds(timeout)
        timer.schedule(deadline: deadline, repeating: 2)
        timer.setEventHandler { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        timer.resume()
        defer {
            try? source.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            timer.cancel()
        }
        if !input.isEmpty { try source.fileHandleForWriting.write(contentsOf: Data(input.utf8)) }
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
            if process.terminationReason == .uncaughtSignal {
                let operation = sending ? "发送" : (args.first == "login" ? "登录检查" : "额度查询")
                if process.terminationStatus == SIGKILL, DispatchTime.now() >= deadline {
                    throw Issue(
                        "\(operation)超时（\(timeout) 秒）" + (sending ? "，请求可能已送达，请先核对用量" : "，请检查网络或代理后刷新"))
                }
                throw Issue("\(operation)被中断（信号 \(process.terminationStatus)）")
            }
            let end = try diagnostic.seekToEnd()
            try diagnostic.seek(toOffset: end > 65536 ? end - 65536 : 0)
            let errors = try diagnostic.read(upToCount: 65536) ?? Data()
            throw Issue.diagnose(
                String(decoding: errors + buffer.suffix(65536), as: UTF8.self),
                code: process.terminationStatus)
        }
        if finalMessage {
            guard let file = try? FileHandle(forReadingFrom: resultFile) else {
                throw Issue("CLI 已退出，但未返回最终回复，请核对用量")
            }
            defer { try? file.close() }
            return try file.read(upToCount: 2_000_000) ?? Data()
        }
        return buffer
    }

}
