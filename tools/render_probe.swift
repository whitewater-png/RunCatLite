import AppKit
import QuartzCore

// RunCatLite と同じレイヤー構成（背景色 + マスク画像）をオフスクリーンで描画し、
// 「色 + マスク」の合成が猫のシルエットになることを確認するための検証ツール。
// usage: swift render_probe.swift <assets-dir> <out.png> <white|black>

let args = CommandLine.arguments
guard args.count >= 4 else {
    print("usage: render_probe.swift <assets-dir> <out.png> <white|black>")
    exit(1)
}
let assetsDir = args[1]
let outPath = args[2]
let tint = args[3] == "white" ? NSColor.white : NSColor.black

func loadFrames(_ dir: String) -> [NSImage] {
    (0...4).compactMap { i in NSImage(contentsOfFile: "\(dir)/cat-frame-\(i).png") }
}

let frames = loadFrames(assetsDir)
guard frames.count == 5 else {
    print("frames not found in \(assetsDir)")
    exit(1)
}

let pointSize = CGSize(width: frames[0].size.width / 2, height: frames[0].size.height / 2)

// アプリと同じ構成
let runner = CALayer()
runner.contentsScale = 2.0
runner.masksToBounds = true
runner.frame = CGRect(origin: .zero, size: pointSize)
runner.backgroundColor = tint.cgColor

let mask = CALayer()
mask.contentsScale = 2.0
mask.frame = CGRect(origin: .zero, size: pointSize)
mask.contents = frames[2]          // アニメーションの1フレームを静的に
mask.contentsGravity = .resize

runner.mask = mask

// 背景（メニューバー相当）を敷いて描画
let scale: CGFloat = 4.0
let pxW = Int(pointSize.width * scale)
let pxH = Int(pointSize.height * scale)
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pxW,
    pixelsHigh: pxH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

// メニューバー風の背景（ティントのコントラスト確認用に中間色）
cg.setFillColor(CGColor(red: 0.35, green: 0.40, blue: 0.50, alpha: 1.0))
cg.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))

cg.saveGState()
cg.scaleBy(x: scale, y: scale)
runner.render(in: cg)
cg.restoreGState()
NSGraphicsContext.restoreGraphicsState()

let data = rep.representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: outPath))

// 塗られた画素の割合と、色が tint と一致するか（シルエット判定）
var tinted = 0
var bg = 0
for y in 0..<pxH {
    for x in 0..<pxW {
        guard let c = rep.colorAt(x: x, y: y) else { continue }
        let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
        if r > 0.9 && g > 0.9 && b > 0.9 { tinted += 1 }
        if r < 0.1 && g < 0.1 && b < 0.1 { tinted += tint == .black ? 1 : 0 }
        if abs(r - 0.35) < 0.02 && abs(g - 0.40) < 0.02 { bg += 1 }
    }
}
let total = pxW * pxH
print("size=\(pxW)x\(pxH) tintPixels=\(tinted) (\(String(format: "%.1f", 100.0 * Double(tinted) / Double(total)))%) bgPixels=\(bg)")
