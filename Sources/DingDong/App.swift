import Engine
import ServiceManagement
import SwiftUI

@main
struct DingDong: App {
    @NSApplicationDelegateAdaptor(WindowController.self) private var controller

    var body: some Scene {
        MenuBarExtra {
            Button("打开 DingDong") { controller.show() }
            Divider()
            Button("退出 DingDong") { NSApp.terminate(nil) }
        } label: {
            StatusIcon(model: controller.model)
        }.commands {
            CommandGroup(replacing: .appSettings) {
                Button("打开 DingDong") { controller.show() }.keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

struct StatusIcon: View {
    @ObservedObject var model: Monitor
    var body: some View {
        Image(systemName: model.busy ? "bell.badge" : model.plan.enabled ? "bell.fill" : "bell")
    }
}

@MainActor
final class WindowController: NSObject, NSApplicationDelegate {
    lazy var model = Monitor()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        show()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }
    func show() {
        if window == nil {
            let panel = NSHostingController(rootView: Panel(model: model))
            let main = NSWindow(contentViewController: panel)
            main.title = "DingDong"
            main.styleMask = [.titled, .closable, .miniaturizable]
            main.isReleasedWhenClosed = false
            main.collectionBehavior.insert(.moveToActiveSpace)
            main.center()
            window = main
        }
        guard let window else { return }
        NSApp.unhide(nil)
        if window.isMiniaturized { window.deminiaturize(nil) }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        model.tick(force: true)
    }
}

@MainActor
final class Monitor: NSObject, ObservableObject {
    private let defaults = UserDefaults.standard
    @Published var plan: Schedule {
        didSet { defaults.set(try? JSONEncoder().encode(plan), forKey: prefix + "plan") }
    }
    @Published var quota: Quota?
    @Published var busy = false
    @Published var live = false
    @Published var status = "正在连接"
    @Published var records: [String] {
        didSet { defaults.set(records, forKey: prefix + "records") }
    }
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published private(set) var isAGY: Bool
    @Published private(set) var groups: [Antigravity.Group] = []
    @Published private(set) var target = ""
    @Published private(set) var effort = ""
    @Published private(set) var choices = ModelChoice.codex()
    @Published var reply: Reply?
    @Published var failure: String?
    var efforts: [String] {
        if isAGY { return ["none", "low", "medium", "high", "xhigh", "max"] }
        return choices.first { $0.slug == target }?.efforts ?? ["low", "medium", "high", "xhigh"]
    }
    func chooseEffort(_ value: String) {
        guard !plan.enabled, !busy else { return }
        effort = value
        defaults.set(value, forKey: prefix + "effort")
    }
    private func loadOptions() {
        target = defaults.string(forKey: prefix + "target") ?? ""
        effort = defaults.string(forKey: prefix + "effort") ?? ""
        reply = nil
        failure = nil
    }
    private var targetModel: String? { target.isEmpty ? nil : target }
    var needsTarget: Bool { isAGY && live && quota == nil }

    func chooseModel(_ value: String) {
        guard !plan.enabled, !busy else { return }
        target = value
        defaults.set(value, forKey: prefix + "target")
        chooseEffort("")
        guard isAGY else { return }
        plan.restart(at: Date())
        quota = Antigravity.selectedQuota(groups, model: targetModel)
    }

    private var prefix: String { isAGY ? "agy." : "" }
    var harness: any Harness {
        let selected = effort.isEmpty ? nil : effort
        if isAGY { return Antigravity(model: targetModel, effort: selected) }
        return Codex(model: targetModel, effort: selected)
    }
    var missingCLI: Bool { isAGY && Antigravity().location.isEmpty }
    private var lastRead = Date.distantPast

    private static func savedPlan(agy: Bool) -> Schedule {
        let key = agy ? "agy.plan" : "plan"
        if let data = UserDefaults.standard.data(forKey: key),
            let saved = try? JSONDecoder().decode(Schedule.self, from: data)
        {
            return saved
        }
        var initial = Schedule()
        initial.automatic = !agy
        return initial
    }

    func select(_ agy: Bool) {
        guard !busy, !plan.enabled, agy != isAGY else { return }
        groups = []
        isAGY = agy
        loadOptions()
        var saved = Self.savedPlan(agy: agy)
        saved.enabled = false
        plan = saved
        records = defaults.stringArray(forKey: prefix + "records") ?? []
        defaults.set(agy, forKey: "useAntigravity")
        live = false
        quota = nil
        status = "正在连接"
        tick(force: true)
    }

    override init() {
        let agy = UserDefaults.standard.bool(forKey: "useAntigravity")
        isAGY = agy
        plan = Self.savedPlan(agy: agy)
        records = UserDefaults.standard.stringArray(forKey: agy ? "agy.records" : "records") ?? []
        super.init()
        loadOptions()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    @objc private func wake() { tick(force: true) }

    func record(_ title: String) {
        records = Array(
            (["\(Date().formatted(.dateTime.month().day().hour().minute()))  \(title)"] + records).prefix(12))
    }

    func setLogin(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { record("登录启动设置失败，请检查系统设置") }
        login = SMAppService.mainApp.status == .enabled
    }

    func update(_ edit: (inout Schedule) -> Void) {
        edit(&plan)
        plan.restart(at: Date())
        tick(force: plan.enabled)
    }

    func tick(force: Bool = false, manual: Bool = false) {
        guard !busy else { return }
        let now = Date()
        let due = plan.automatic && (plan.boundary ?? .distantFuture) <= now
        let check = force || manual || (plan.enabled && now.timeIntervalSince(lastRead) >= (due ? 60 : 300))
        guard check || (plan.enabled && !plan.automatic) else { return }
        busy = true
        Task {
            if check { await refresh() }
            defer { busy = false }
            let fresh = live && Date().timeIntervalSince(lastRead) < 300
            let current = fresh ? quota : nil
            let kind = manual ? "手动" : plan.automatic ? "额度恢复" : "每日定时"
            if manual, let reason = current?.blockReason {
                reportFailure("未发送 · " + reason)
                return
            }
            let previousSlot = plan.lastSlot
            let send = (check || !plan.automatic) && plan.claim(Date(), quota: current, manual: manual)
            if !send, previousSlot != plan.lastSlot, let reason = current?.blockReason {
                reportFailure("定时跳过 · " + reason)
            }
            if send {
                let message = plan.message.trimmingCharacters(in: .whitespacesAndNewlines)
                reply = nil
                failure = nil
                record("\(kind) · 开始发送")
                do {
                    let result = try await Task.detached { [harness] in try harness.send(message) }.value
                    reply = result
                    record("\(kind) · " + result.summary)
                    await refresh()
                } catch {
                    reportFailure(
                        "\(kind)失败 · " + ((error as? Issue)?.localizedDescription ?? "本地 CLI 启动或读写失败"))
                }
            }
        }
    }

    private func reportFailure(_ reason: String) {
        reply = nil
        failure = reason
        record(reason)
    }

    private func refresh() async {
        lastRead = Date()
        status = "正在查询额度…"
        do {
            if let agy = harness as? Antigravity {
                groups = try await Task.detached { try agy.groups() }.value
                quota = Antigravity.selectedQuota(groups, model: targetModel)
            } else {
                choices = ModelChoice.codex()
                quota = try await Task.detached { [harness] in try harness.read() }.value
            }
            live = true
            status = "实时查询 · " + Date().formatted(date: .omitted, time: .shortened)
        } catch {
            groups = []
            quota = await Task.detached { [harness] in harness.cached() }.value
            live = false
            status = (quota == nil ? "" : "仅本地快照 · ") + error.localizedDescription
        }
    }
}

struct Panel: View {
    @ObservedObject var model: Monitor
    @State private var time = Date()
    private var plan: Schedule { model.plan }
    private let tint = Color.indigo
    private func stamp(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 48, height: 48)
                    VStack(alignment: .leading) {
                        Text("DingDong").font(.title2.bold())
                        Text(
                            "v"
                                + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                                    as? String ?? "")
                        ).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.busy { ProgressView().controlSize(.small) }
                    Button {
                        model.tick(force: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(model.busy).help("刷新额度")
                }
                Picker("服务", selection: Binding(get: { model.isAGY }, set: model.select)) {
                    Text("Codex").tag(false)
                    Text("Antigravity").tag(true)
                }.pickerStyle(.segmented).labelsHidden().disabled(model.busy || plan.enabled)
                    .help("暂停自动发送后可切换服务")
                if model.missingCLI {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("未找到 Antigravity CLI", systemImage: "terminal").fontWeight(.semibold)
                        Text("请安装 agy 并在终端首次登录，完成后点右上角刷新。").fixedSize(horizontal: false, vertical: true)
                        Link(
                            "查看 Google 安装指南 ↗",
                            destination: URL(
                                string: "https://antigravity.google/docs/getting-started/?tab=cli")!)
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
                        tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        if model.isAGY {
                            ForEach(model.groups) { group in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(group.name).fontWeight(.semibold)
                                        Spacer()
                                        Text("5 小时剩余 \(100 - group.quota.used)%").monospacedDigit()
                                    }
                                    ProgressView(value: Double(100 - group.quota.used), total: 100)
                                    HStack {
                                        if let reset = group.quota.reset { Text("重置 " + stamp(reset)) }
                                        Spacer()
                                        if let week = group.quota.weekly { Text("本周剩余 \(100-week)%") }
                                    }.font(.caption)
                                }
                            }
                            Picker("发送模型", selection: Binding(get: { model.target }, set: model.chooseModel))
                            {
                                Text("agy 默认模型").tag("")
                                if !model.target.isEmpty
                                    && !model.groups.contains(where: { $0.models.contains(model.target) })
                                {
                                    Text(model.target + "（未匹配）").tag(model.target)
                                }
                                ForEach(model.groups) { group in
                                    ForEach(group.models, id: \.self) { name in Text(name).tag(name) }
                                }
                            }.disabled(model.busy || plan.enabled)
                            if model.needsTarget && plan.automatic {
                                Text("请先暂停自动发送并选择具体模型，才能按对应组的额度触发。")
                                    .font(.caption).foregroundStyle(.orange).fixedSize(
                                        horizontal: false, vertical: true)
                            }
                        } else {
                            HStack(alignment: .firstTextBaseline) {
                                Text("5 小时剩余").fontWeight(.medium)
                                Spacer()
                                Text(model.quota.map { "\(100-$0.used)%" } ?? "—").font(.title.bold())
                                    .monospacedDigit()
                            }
                            ProgressView(value: Double(100 - (model.quota?.used ?? 100)), total: 100)
                            if let q = model.quota {
                                HStack {
                                    if let reset = q.reset { Text("重置 " + stamp(reset)) }
                                    Spacer()
                                    if let week = q.weekly { Text("本周剩余 \(100-week)%") }
                                }.font(.caption)

                            }
                        }
                        if model.live, let reason = model.quota?.blockReason {
                            Text(reason).font(.callout).foregroundStyle(.orange)
                        }
                        Text(model.status).font(.caption).foregroundStyle(
                            model.live ? Color.secondary : .orange
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }.padding(14).background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))

                }
                VStack(alignment: .leading, spacing: 6) {
                    if !model.isAGY {
                        Picker("发送模型", selection: Binding(get: { model.target }, set: model.chooseModel)) {
                            Text("Codex 默认模型").tag("")
                            if !model.target.isEmpty
                                && !model.choices.contains(where: { $0.slug == model.target })
                            {
                                Text(model.target).tag(model.target)
                            }
                            ForEach(model.choices, id: \.slug) { Text($0.slug).tag($0.slug) }
                        }
                        if model.choices.isEmpty {
                            Text("暂无模型缓存，请登录 Codex 后刷新").font(.caption)
                        }
                    }
                    Picker("推理强度", selection: Binding(get: { model.effort }, set: model.chooseEffort)) {
                        Text("默认").tag("")
                        ForEach(model.efforts, id: \.self) { Text($0).tag($0) }
                    }
                    if plan.enabled { Text("暂停自动发送后可修改模型和强度").font(.caption).foregroundStyle(.secondary) }
                }.disabled(model.busy || plan.enabled)
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(
                        "启用自动发送",
                        isOn: Binding(
                            get: { plan.enabled },
                            set: { value in
                                model.update { $0.enabled = value }
                            })
                    ).toggleStyle(.switch).disabled(
                        (empty || model.missingCLI || (plan.automatic && model.needsTarget)) && !plan.enabled
                    ).fontWeight(
                        .semibold)
                    Picker(
                        "模式",
                        selection: Binding(
                            get: { plan.automatic },
                            set: { value in
                                model.update { $0.automatic = value }
                            })
                    ) {
                        Text("额度重置后").tag(true)
                        Text("每日定时").tag(false)
                    }.pickerStyle(.segmented).labelsHidden().disabled(plan.enabled)
                    if plan.automatic {
                        Text(
                            plan.enabled
                                ? (plan.boundary.map { "预计重置 " + stamp($0) } ?? "等待实时额度确认，每 5 分钟检查一次")
                                : "开启时若 5 小时额度为满，可能立即发送一次。"
                        )
                        .font(.callout).foregroundStyle(.secondary)
                    } else {
                        times.disabled(plan.enabled)
                        if model.isAGY {
                            Text("定时发送使用所选模型，查不到额度时仍会尝试。").font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let date = plan.next(Date()) { Text("下次计划 " + stamp(date)).font(.caption) }
                    }
                    TextField(
                        "发送内容",
                        text: Binding(
                            get: { plan.message },
                            set: { value in
                                model.plan.message = String(value.prefix(120))
                            })
                    ).textFieldStyle(.roundedBorder).disabled(plan.enabled)
                    HStack {
                        Text(model.isAGY ? "独立会话 · 消耗真实额度" : "独立临时会话 · 消耗真实额度").font(.caption)
                            .foregroundStyle(
                                .secondary)
                        Spacer()
                        Button("立即发送") { model.tick(manual: true) }
                            .buttonStyle(.borderedProminent).disabled(empty || model.missingCLI)
                    }
                }.disabled(model.busy)
                if let failure = model.failure {
                    Label(failure, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                } else if let reply = model.reply {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(reply.summary, systemImage: "text.bubble.fill").fontWeight(.semibold)
                        Text(reply.text).textSelection(.enabled).lineLimit(4)
                        if reply.match != nil {
                            Text("仅检查回复字样，不能据此判断模型能力。").font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(
                        tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                Divider()
                if !model.records.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(model.records.indices, id: \.self) { i in Text(model.records[i]) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 62).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Toggle("登录时启动", isOn: Binding(get: { model.login }, set: model.setLogin))
                    Spacer()
                    Button("退出 DingDong") { NSApp.terminate(nil) }.buttonStyle(.plain)
                }.font(.callout)
            }.padding(18).frame(width: 410).tint(tint)
        }.frame(width: 410, height: min(690, (NSScreen.main?.visibleFrame.height ?? 820) - 65))
    }
    var empty: Bool { plan.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var times: some View {
        VStack(alignment: .leading) {
            HStack {
                DatePicker("时间", selection: $time, displayedComponents: .hourAndMinute)
                Spacer()
                Button("添加") {
                    let c = Calendar.current
                    let minute = c.component(.hour, from: time) * 60 + c.component(.minute, from: time)
                    model.plan.times = Array(Set(plan.times + [minute])).sorted()
                }.disabled(plan.times.count >= 12)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                ForEach(plan.times, id: \.self) { n in
                    Button(String(format: "%02d:%02d ×", n / 60, n % 60)) {
                        model.plan.times.removeAll { $0 == n }
                    }.disabled(plan.times.count == 1)
                }
            }
        }
    }
}
