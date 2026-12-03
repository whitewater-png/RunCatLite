//
//  SparklineView.swift — メニュー内に出す履歴グラフ（CPU / メモリ）
//
//  メニューを開いたときだけ描画する。閉じている間は描き直さない。
//  値は 0.0〜1.0 の比率を 60 点（2秒間隔で約2分）保持する。
//  X 軸は点数によらず常に 60 枠で固定し、右端を最新にする。
//

import AppKit

private enum Layout {
    static let width: CGFloat = 260
    static let rowHeight: CGFloat = 26
    static let labelWidth: CGFloat = 78
    static let leftInset: CGFloat = 25
    static let rightMargin: CGFloat = 10
    static let verticalInset: CGFloat = 3
    static let slotCount = 60
    /// ラベルを他の行の文字に揃えるための左余白
    static let textGutter: CGFloat = Layout.leftInset + Layout.rightMargin
}

final class SparklineView: NSView {
    private var cpuSamples: [Double] = []
    private var memorySamples: [Double] = []

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Layout.width, height: Layout.rowHeight * 2))
        setAccessibilityRole(.image)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: Layout.width, height: Layout.rowHeight * 2)
    }

    /// メニューの幅に合わせる（ラベルは他の行と同じ位置から始める）
    func setWidth(_ width: CGFloat) {
        guard abs(frame.width - width) > 0.5 else { return }
        frame.size.width = width
        needsDisplay = true
    }

    /// 幅は「一番長い行の文字幅」と「メニュー幅」の大きい方に合わせる。
    /// （このビューの幅がメニュー幅を押し広げることはない＝実測で確認済み）
    static func width(forTextWidth textWidth: CGFloat, menuWidth: CGFloat) -> CGFloat {
        let byText = textWidth + Layout.textGutter
        let byMenu = menuWidth > 0 ? menuWidth - 8 : byText
        return min(520, max(Layout.width, max(byText, byMenu)))
    }

    func update(cpu: [Double], memory: [Double]) {
        cpuSamples = cpu
        memorySamples = memory
        let cpuText = cpu.last.map { "\(Int(($0 * 100).rounded()))%" } ?? "-"
        let memoryText = memory.last.map { "\(Int(($0 * 100).rounded()))%" } ?? "-"
        setAccessibilityLabel("CPU \(cpuText)、メモリ \(memoryText)")
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.labelColor,
        ]

        drawRow(samples: cpuSamples, title: "CPU", color: .systemOrange,
                originY: 0, labelAttributes: labelAttributes)
        drawRow(samples: memorySamples, title: "メモリ", color: .systemBlue,
                originY: Layout.rowHeight, labelAttributes: labelAttributes)
    }

    private func drawRow(
        samples: [Double],
        title: String,
        color: NSColor,
        originY: CGFloat,
        labelAttributes: [NSAttributedString.Key: Any]
    ) {
        let text = samples.last.map { "\(title) \(Int(($0 * 100).rounded()))%" } ?? title
        NSAttributedString(string: text, attributes: labelAttributes)
            .draw(at: NSPoint(x: Layout.leftInset, y: originY + 7))

        guard !samples.isEmpty else { return }

        let graphRect = NSRect(
            x: Layout.leftInset + Layout.labelWidth,
            y: originY + Layout.verticalInset,
            width: bounds.width - Layout.leftInset - Layout.labelWidth - Layout.rightMargin,
            height: Layout.rowHeight - Layout.verticalInset * 2 - 2
        )

        // 塗り（線の下側）→ 線 の順に描く
        color.withAlphaComponent(0.22).setFill()
        path(samples: samples, in: graphRect, closed: true).fill()

        color.setStroke()
        let line = path(samples: samples, in: graphRect, closed: false)
        line.lineWidth = 1.5
        line.lineJoinStyle = .round
        line.lineCapStyle = .round
        line.stroke()
    }

    /// 右端を最新として、常に 60 枠ぶんの幅で描く
    private func path(samples: [Double], in rect: NSRect, closed: Bool) -> NSBezierPath {
        let step = rect.width / CGFloat(Layout.slotCount - 1)
        let path = NSBezierPath()

        for (index, value) in samples.enumerated() {
            let offsetFromLatest = CGFloat(samples.count - 1 - index)
            let x = rect.maxX - offsetFromLatest * step
            let y = rect.maxY - CGFloat(min(max(value, 0), 1)) * rect.height
            if index == 0 {
                path.move(to: NSPoint(x: x, y: y))
            } else {
                path.line(to: NSPoint(x: x, y: y))
            }
        }

        if closed, samples.count > 1 {
            let firstX = rect.maxX - CGFloat(samples.count - 1) * step
            path.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
            path.line(to: NSPoint(x: firstX, y: rect.maxY))
            path.close()
        }
        return path
    }
}
