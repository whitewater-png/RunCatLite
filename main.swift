//
//  RunCatLite — メニューバーで走る猫（最小構成）
//
//  元ネタ: RunCat Neo / RunCat (c) Kyome22, Apache License 2.0
//  https://github.com/runcat-dev/RunCatNeo
//  猫の画像素材は同ライセンスに従って同梱しています（LICENSE-NOTICE.md 参照）。
//  本ファイルは画像素材を除き独自実装です。
//

import AppKit
import Darwin
import QuartzCore
import ServiceManagement

private enum SpeedMode: Int, CaseIterable {
    case auto = 0
    case slow = 1
    case normal = 2
    case fast = 3

    var title: String {
        switch self {
        case .auto: return "自動（CPU連動）"
        case .slow: return "ゆっくり（0.5倍）"
        case .normal: return "ふつう（1倍）"
        case .fast: return "はやい（2倍）"
        }
    }

    /// 現在の選択を示す短い名前（メニュー項目の見出し用）
    var shortName: String {
        switch self {
        case .auto: return "自動"
        case .slow: return "ゆっくり"
        case .normal: return "ふつう"
        case .fast: return "はやい"
        }
    }

    /// 固定モードの再生倍率（そのまま使う）。nil なら CPU 連動。
    var fixedMultiplier: Float? {
        switch self {
        case .auto: return nil
        case .slow: return 0.5
        case .normal: return 1.0
        case .fast: return 2.0
        }
    }
}

private typealias CPUTicks = (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var runnerLayer: CALayer!
    private var maskLayer: CALayer!

    private var timer: Timer?
    private var lastTicks: CPUTicks?
    private var speedItem: NSMenuItem?
    private var currentMultiplier: Float = 1.0   // いま画面で再生している倍率（なめらかに目標へ寄せる）
    private var targetMultiplier: Float = 1.0    // 目標の倍率
    private var rampTimer: Timer?
    private var smoothedCPU: Double?             // CPU 使用率をならした値（自動モードの入力）
    private var lastCPURatio: Double?            // 直近に測った生の CPU 使用率（表示用）
    /// 1倍のときのコマ送り速度（コマ/秒）。ゆっくり=5、ふつう=10、はやい=20 になる
    private static let baseFPS: Double = 10.0
    private var currentTintIsDark: Bool?
    private var appearanceObservation: NSKeyValueObservation?
    private var storageItem: NSMenuItem?
    private var memoryItem: NSMenuItem?
    private var batteryItem: NSMenuItem?
    private var gpuItem: NSMenuItem?
    private var sparklineView: SparklineView?
    private var cpuHistory: [Double] = []
    private var memoryHistory: [Double] = []
    private let historyLimit = 60

    private var speedMode: SpeedMode {
        get { SpeedMode(rawValue: UserDefaults.standard.integer(forKey: "speedMode")) ?? .auto }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "speedMode") }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        guard let frames = loadFrames() else {
            NSLog("RunCatLite: 猫の画像が見つかりません")
            presentError("猫の画像が見つからないため起動できませんでした。")
            return
        }
        guard let button = makeStatusItem() else {
            NSLog("RunCatLite: メニューバー項目を作成できません")
            presentError("メニューバー項目を作成できなかったため終了します。")
            return
        }

        // 2x 画像なので表示は半分のサイズ（メニューバーの高さに収める）
        let size = CGSize(width: frames[0].size.width / 2, height: frames[0].size.height / 2)

        let runner = CALayer()
        runner.contentsScale = 2.0
        runner.masksToBounds = true
        runner.frame = centeredFrame(in: button, size: size)

        let mask = CALayer()
        mask.contentsScale = 2.0
        mask.frame = CGRect(origin: .zero, size: size)

        let anim = CAKeyframeAnimation(keyPath: "contents")
        anim.values = frames
        anim.duration = Double(frames.count) / Self.baseFPS
        anim.calculationMode = .discrete
        anim.repeatCount = .infinity
        anim.isRemovedOnCompletion = false
        mask.add(anim, forKey: "running")

        runner.mask = mask
        button.layer?.addSublayer(runner)
        runnerLayer = runner
        maskLayer = mask

        updateTint()
        observeAppearance()
        installMenu()
        startSampling()
        NSLog("RunCatLite: started (\(frames.count) frames, \(size.width)x\(size.height)pt)")
    }

    // MARK: - Status item

    private func makeStatusItem() -> NSStatusBarButton? {
        statusItem = NSStatusBar.system.statusItem(withLength: 30)
        guard let button = statusItem.button else { return nil }
        button.wantsLayer = true
        button.title = ""
        button.toolTip = "RunCatLite"
        button.setAccessibilityLabel("RunCatLite（CPU負荷で走る猫）")
        return button
    }

    /// ボタンの高さに合わせて猫を縦中央に置く
    private func centeredFrame(in button: NSStatusBarButton, size: CGSize) -> CGRect {
        let height = button.bounds.height > 0 ? button.bounds.height : 24
        let y = max(0, (height - size.height) / 2)
        return CGRect(x: 2, y: y, width: size.width, height: size.height)
    }

    // MARK: - Images

    private func loadFrames() -> [NSImage]? {
        let images: [NSImage] = (0...4).compactMap { index in
            guard let url = Bundle.main.url(forResource: "cat-frame-\(index)", withExtension: "png"),
                  let image = NSImage(contentsOf: url) else { return nil }
            return image
        }
        return images.count == 5 ? images : nil
    }

    private func presentError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "RunCatLite"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "終了")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        NSApp.terminate(nil)
    }

    // MARK: - Appearance

    private func observeAppearance() {
        appearanceObservation = statusItem.button?.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateTint() }
        }
    }

    private func updateTint() {
        let appearance = statusItem.button?.effectiveAppearance ?? NSApp.effectiveAppearance
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        guard currentTintIsDark != isDark else { return }
        currentTintIsDark = isDark
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        runnerLayer.backgroundColor = (isDark ? NSColor.white : NSColor.black).cgColor
        CATransaction.commit()
    }

    // MARK: - Menu

    private func installMenu() {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let speedItem = NSMenuItem(title: "走る速さ", action: nil, keyEquivalent: "")
        self.speedItem = speedItem
        let speedMenu = NSMenu()
        for mode in SpeedMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(selectSpeed(_:)), keyEquivalent: "")
            item.tag = mode.rawValue
            item.target = self
            item.state = (mode == speedMode) ? .on : .off
            speedMenu.addItem(item)
        }
        speedItem.submenu = speedMenu
        menu.addItem(speedItem)
        updateSpeedLabels()
        menu.addItem(.separator())

        // 履歴グラフ（メニューを開いたときだけ描く）
        let graphItem = NSMenuItem(title: "履歴（2分）", action: nil, keyEquivalent: "")
        let sparkline = SparklineView()
        graphItem.view = sparkline
        sparklineView = sparkline
        menu.addItem(graphItem)
        menu.addItem(.separator())

        // クリックで開くたびに最新値を出す（menuNeedsUpdate で更新）
        let storage = NSMenuItem(title: "ストレージ: …", action: #selector(copyInfo(_:)), keyEquivalent: "")
        storage.target = self
        menu.addItem(storage)
        storageItem = storage

        let memory = NSMenuItem(title: "メモリ: …", action: #selector(copyInfo(_:)), keyEquivalent: "")
        memory.target = self
        menu.addItem(memory)
        memoryItem = memory

        let battery = NSMenuItem(title: "バッテリー: …", action: #selector(copyInfo(_:)), keyEquivalent: "")
        battery.target = self
        menu.addItem(battery)
        batteryItem = battery

        let gpu = NSMenuItem(title: "GPU: …", action: #selector(copyInfo(_:)), keyEquivalent: "")
        gpu.target = self
        menu.addItem(gpu)
        gpuItem = gpu

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: "ログイン時に起動", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        menu.addItem(NSMenuItem(title: "RunCatLite \(version)", action: nil, keyEquivalent: ""))
        let quit = NSMenuItem(title: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)

        statusItem.menu = menu
    }

    /// システム設定側で状態が変わっていても、開くたびに実際の状態を読み直す
    func menuNeedsUpdate(_ menu: NSMenu) {
        sparklineView?.update(cpu: cpuHistory, memory: memoryHistory)
        updateSpeedLabels()
        storageItem?.title = Monitor.storageLine()
        memoryItem?.title = Monitor.memoryLine()
        batteryItem?.title = Monitor.batteryLine()
        gpuItem?.title = Monitor.gpuLine()

        fitGraph(to: menu)
        refreshLoginItemState(menu)
    }

    /// グラフの幅を「メニューの中で一番長い行」に合わせる（値が変われば自動で追従する）
    private func fitGraph(to menu: NSMenu) {
        guard let view = sparklineView else { return }
        let font = NSFont.menuFont(ofSize: 0)
        let widest = menu.items
            .map(\.title)
            .filter { !$0.isEmpty }
            .map { ($0 as NSString).size(withAttributes: [.font: font]).width }
            .max() ?? 0
        view.setWidth(SparklineView.width(forTextWidth: widest, menuWidth: menu.size.width))
    }

    /// ログイン項目の表示だけを更新する（値を取り直さない）
    private func refreshLoginItemState(_ menu: NSMenu) {
        guard let item = menu.items.first(where: { $0.action == #selector(toggleLoginItem) }) else { return }
        let status = LoginItem.status
        item.state = (status == .enabled) ? .on : .off
        item.title = (status == .requiresApproval) ? "ログイン時に起動（要承認）" : "ログイン時に起動"
    }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        guard let mode = SpeedMode(rawValue: sender.tag) else { return }
        speedMode = mode
        sender.menu?.items.forEach { $0.state = ($0.tag == mode.rawValue) ? .on : .off }
        smoothedCPU = nil   // 自動に戻したときに古い平均を引きずらない
        applySpeed(cpuRatio: lastCPURatio)
    }

    /// クリックで内容をコピー（値をすぐ貼れるように）
    @objc private func copyInfo(_ sender: NSMenuItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(sender.title, forType: .string)
    }

    @objc private func toggleLoginItem() {
        _ = LoginItem.toggle()
        if let menu = statusItem.menu { refreshLoginItemState(menu) }
        if LoginItem.status == .requiresApproval { presentApprovalHint() }
    }

    private func presentApprovalHint() {
        let alert = NSAlert()
        alert.messageText = "承認が必要です"
        alert.informativeText = "システム設定 > 一般 > ログイン項目 で RunCatLite を許可してください。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: - CPU sampling

    private func startSampling() {
        lastTicks = cpuTicks()
        tick()
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.2   // 2秒 ±0.2秒の猶予で電力消費を抑える
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return (info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3)
    }

    /// CPU 使用率（0〜1）。32bit tick のラップは &- の差分で吸収する。
    /// nice 付きの負荷も含める（重いバックグラウンド処理を取りこぼさない）。
    private func cpuUsageRatio() -> Double? {
        guard let now = cpuTicks() else { return nil }
        guard let last = lastTicks else {
            lastTicks = now
            return nil
        }
        lastTicks = now
        let du = UInt64(now.user &- last.user)
        let ds = UInt64(now.system &- last.system)
        let dn = UInt64(now.nice &- last.nice)
        let di = UInt64(now.idle &- last.idle)
        let busy = du + ds + dn
        let total = busy + di
        // tick 境界をまたいだ僅かな区間は比率が暴れるので捨てる（全コア合算で秒あたり数百 tick）
        guard total >= 40 else { return nil }
        return min(max(Double(busy) / Double(total), 0.0), 1.0)
    }

    /// 2秒ごとの更新: 履歴を貯めて、グラフを更新し、歩く速さを決める
    private func tick() {
        updateTint()

        let ratio = cpuUsageRatio()
        if let ratio { lastCPURatio = ratio }
        if let ratio { appendHistory(&cpuHistory, ratio) }
        if let usage = Monitor.memoryUsage(), usage.total > 0 {
            appendHistory(&memoryHistory, min(max(Double(usage.used) / Double(usage.total), 0.0), 1.0))
        }
        sparklineView?.update(cpu: cpuHistory, memory: memoryHistory)

        applySpeed(cpuRatio: ratio)
    }

    private func appendHistory(_ buffer: inout [Double], _ value: Double) {
        buffer.append(value)
        if buffer.count > historyLimit {
            buffer.removeFirst(buffer.count - historyLimit)
        }
    }

    /// 自動モードの倍率。CPU 率は普段 5〜10% 台なので、低負荷でも差が見えるよう
    /// 曲線（べき乗）で持ち上げる。0% → 0.5倍、25% → 約1.4倍、50% → 2倍、100% → 3倍
    static func autoMultiplier(forCPU ratio: Double) -> Float {
        let r = min(max(ratio, 0.0), 1.0)
        return Float(0.5 + 2.5 * pow(r, 0.7))
    }

    private func applySpeed(cpuRatio: Double?) {
        let target: Float
        if let fixed = speedMode.fixedMultiplier {
            target = fixed
        } else if let ratio = cpuRatio {
            // 2秒ごとの測定の揺れをならす（指数移動平均）
            let smoothed = smoothedCPU.map { $0 + (ratio - $0) * 0.6 } ?? ratio
            smoothedCPU = smoothed
            target = Self.autoMultiplier(forCPU: smoothed)
        } else {
            updateSpeedLabels()
            return   // 取得できなかった回は速度を変えない（急に遅くしない）
        }
        targetMultiplier = target
        startRamp()
        updateSpeedLabels()
    }

    /// 現在値を目標へなめらかに寄せる（0.1秒ごとに差の25%ずつ。約1.5秒で到達）。
    /// 寄せている間だけタイマーを動かし、到達したら止める。
    private func startRamp() {
        guard rampTimer == nil, abs(targetMultiplier - currentMultiplier) > 0.005 else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let diff = self.targetMultiplier - self.currentMultiplier
            if abs(diff) < 0.02 {
                self.currentMultiplier = self.targetMultiplier
                self.setLayerSpeed(self.currentMultiplier)
                timer.invalidate()
                self.rampTimer = nil
                return
            }
            self.currentMultiplier += diff * 0.25
            self.setLayerSpeed(self.currentMultiplier)
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        rampTimer = timer
    }

    /// 再生位置を保ったまま速さだけ変える（コマが飛ばないように基準時刻を取り直す）
    private func setLayerSpeed(_ value: Float) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maskLayer.timeOffset = maskLayer.convertTime(CACurrentMediaTime(), from: nil)
        maskLayer.beginTime = CACurrentMediaTime()
        maskLayer.speed = value
        CATransaction.commit()
    }

    /// 「いま何倍で走っているか」をメニュー見出しとツールチップに出す
    private func updateSpeedLabels() {
        let multiplier = String(format: "%.1f", targetMultiplier)
        let text: String
        if speedMode == .auto {
            if let ratio = lastCPURatio {
                text = "走る速さ（自動：CPU \(Int((ratio * 100).rounded()))% → \(multiplier)倍）"
            } else {
                text = "走る速さ（自動：測定中…）"
            }
        } else {
            text = "走る速さ（\(speedMode.shortName)）"
        }
        speedItem?.title = text
        statusItem?.button?.toolTip = text.replacingOccurrences(of: "走る速さ", with: "RunCatLite")
    }
}

// MARK: - Login item

enum LoginItem {
    static var status: SMAppService.Status {
        SMAppService.mainApp.status
    }

    static var isEnabled: Bool {
        status == .enabled
    }

    static func toggle() -> Bool {
        do {
            if status == .enabled {
                try SMAppService.mainApp.unregister()
                return false
            }
            try SMAppService.mainApp.register()
            return status == .enabled
        } catch {
            NSLog("RunCatLite: ログイン項目の変更に失敗 \(error)")
            return status == .enabled
        }
    }
}

// MARK: - Entry point

// 動作確認用: 値を出すだけで終了する（メニューを開かずに検証できる）
if CommandLine.arguments.contains("--print-info") {
    Monitor.allLines().forEach { print($0) }
    exit(0)
}

// 動作確認用: ログイン項目の状態（0=未登録 1=有効 2=承認待ち 3=見つからない）
if CommandLine.arguments.contains("--print-login") {
    print("loginItem status = \(LoginItem.status.rawValue)")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
