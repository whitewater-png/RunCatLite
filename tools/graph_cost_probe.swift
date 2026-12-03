import AppKit
import QuartzCore

// RunCatLite に「履歴グラフ」を足したときに、描画そのものがどれくらい CPU を使うかを測るプローブ。
// 画面には出さず、同じくらいのサイズのビットマップへ折れ線を描き続けて CPU 時間を測る。
// 目安を得るための近似計測（実装は NSView + NSBezierPath でメニュー内に描く）。
// usage: swift graph_cost_probe.swift <fps> <seconds> [--no-encode]

let args = CommandLine.arguments
let fps = args.count > 1 ? Double(args[1]) ?? 10 : 10
let seconds = args.count > 2 ? Double(args[2]) ?? 20 : 20
let encodePNG = !args.contains("--no-encode")

let width = 240
let height = 60
let points = 60

// 60点ぶんのサンプルデータ（CPU使用率ふうの値を事前に作る）
let samples: [Double] = (0..<points).map { index in
    let phase = Double(index) / Double(points) * 6.28
    return 0.2 + 0.6 * abs(sin(phase)) + 0.05 * Double(index % 7)
}

let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: width,
    pixelsHigh: height,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

func drawOnce() {
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext

    cg.setFillColor(CGColor(gray: 0.15, alpha: 1))
    cg.fill(CGRect(x: 0, y: 0, width: width, height: height))

    let path = CGMutablePath()
    let step = CGFloat(width) / CGFloat(points - 1)
    for (index, value) in samples.enumerated() {
        let x = CGFloat(index) * step
        let y = CGFloat(value) * CGFloat(height - 8) + 4
        if index == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    let fill = CGMutablePath()
    fill.addPath(path)
    fill.addLine(to: CGPoint(x: width, y: 0))
    fill.addLine(to: CGPoint(x: 0, y: 0))
    fill.closeSubpath()

    cg.setFillColor(CGColor(red: 0.9, green: 0.45, blue: 0.2, alpha: 0.35))
    cg.addPath(fill)
    cg.fillPath()

    cg.setStrokeColor(CGColor(red: 0.95, green: 0.6, blue: 0.3, alpha: 1))
    cg.setLineWidth(1.5)
    cg.setLineJoin(.round)
    cg.addPath(path)
    cg.strokePath()

    NSGraphicsContext.restoreGraphicsState()

    if encodePNG { _ = bitmap.representation(using: .png, properties: [:]) }
}

func cpuTime() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
        + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
}

// ウォームアップ
for _ in 0..<5 { drawOnce() }

let startCPU = cpuTime()
let startWall = CACurrentMediaTime()
var frameCount = 0

while CACurrentMediaTime() - startWall < seconds {
    drawOnce()
    frameCount += 1
    // 実アプリのタイマーと同じく、次の時刻まで待つ
    let target = startWall + Double(frameCount) / fps
    let now = CACurrentMediaTime()
    if target > now {
        usleep(useconds_t((target - now) * 1_000_000))
    }
}

let elapsed = CACurrentMediaTime() - startWall
let usedCPU = cpuTime() - startCPU
let perFrameMs = usedCPU / Double(frameCount) * 1000
let cpuPercent = usedCPU / elapsed * 100

print(String(
    format: "fps=%4.1f 描画=%4d回/%.1fs  CPU時間=%.3fs  1回あたり=%.2fms  平均CPU=%.2f%%",
    fps, frameCount, elapsed, usedCPU, perFrameMs, cpuPercent
))
