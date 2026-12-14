#!/bin/bash
# Generate QuotaTouch's macOS AppIcon.icns from pure CoreGraphics vector code (Concept A).
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <output.icns>" >&2
    exit 2
fi
output="$1"
out_dir="$(cd "$(dirname "$output")" && pwd)"
out_path="$out_dir/$(basename "$output")"

mkdir -p build
work="$(mktemp -d "$PWD/build/icon.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT

cat > "$work/generate.swift" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, a])!
}

func makeGradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    let colors = stops.map(\.1) as CFArray
    let locations = stops.map(\.0)
    return CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                      colors: colors, locations: locations)!
}

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawIcon(size pixelSize: Int) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pixelSize, height: pixelSize,
                        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Flip to top-left origin in 1024x1024 virtual space (matching SVG coordinates).
    let scale = CGFloat(pixelSize) / 1024.0
    ctx.translateBy(x: 0, y: CGFloat(pixelSize))
    ctx.scaleBy(x: scale, y: -scale)

    // Map Concept A's 896x896 artwork into Apple's standard 824x824 macOS icon grid (100pt inset).
    let gridInset: CGFloat = 100
    let gridSize: CGFloat = 824
    let innerScale = gridSize / 896.0
    func mapRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: gridInset + (x - 64) * innerScale,
               y: gridInset + (y - 64) * innerScale,
               width: w * innerScale,
               height: h * innerScale)
    }
    func mapR(_ r: CGFloat) -> CGFloat { r * innerScale }

    let bodyRect = mapRect(64, 64, 896, 896)
    let bodyRadius = mapR(200)
    let bodyPath = roundedRectPath(bodyRect, radius: bodyRadius)

    // Soft macOS icon drop shadow inside the 100pt outer margin.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18 * scale), blur: 28 * scale, color: srgb(0, 0, 0, 0.36))
    ctx.addPath(bodyPath)
    ctx.setFillColor(srgb(0.16, 0.18, 0.21, 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Base Space Gray metallic gradient fill.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let bgGrad = makeGradient([
        (0.00, srgb(0x48 / 255.0, 0x4d / 255.0, 0x58 / 255.0)),
        (0.45, srgb(0x2c / 255.0, 0x30 / 255.0, 0x38 / 255.0)),
        (1.00, srgb(0x19 / 255.0, 0x1b / 255.0, 0x20 / 255.0)),
    ])
    ctx.drawLinearGradient(bgGrad,
                           start: CGPoint(x: 512, y: bodyRect.minY),
                           end: CGPoint(x: 512, y: bodyRect.maxY),
                           options: [])
    ctx.restoreGState()

    // Subtle metallic inner rim highlight clipped cleanly to the outer squircle silhouette.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    ctx.addPath(bodyPath)
    ctx.setLineWidth(mapR(16))
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let rimGrad = makeGradient([
        (0.00, srgb(1, 1, 1, 0.34)),
        (0.38, srgb(1, 1, 1, 0.06)),
        (1.00, srgb(0, 0, 0, 0.38)),
    ])
    ctx.drawLinearGradient(rimGrad,
                           start: CGPoint(x: 512, y: bodyRect.minY),
                           end: CGPoint(x: 512, y: bodyRect.maxY),
                           options: [])
    ctx.restoreGState()

    // Subtle screen hinge line at top.
    ctx.saveGState()
    ctx.addPath(roundedRectPath(mapRect(192, 168, 640, 24), radius: mapR(12)))
    ctx.setFillColor(srgb(0x10 / 255.0, 0x12 / 255.0, 0x16 / 255.0, 0.65))
    ctx.fillPath()
    ctx.restoreGState()

    // Recessed black Touch Bar glass slot.
    let slotRect = mapRect(144, 256, 736, 204)
    let slotPath = roundedRectPath(slotRect, radius: mapR(52))
    ctx.saveGState()
    ctx.addPath(slotPath)
    ctx.setFillColor(srgb(0x07 / 255.0, 0x08 / 255.0, 0x0a / 255.0, 1))
    ctx.fillPath()
    ctx.addPath(slotPath)
    ctx.setStrokeColor(srgb(1, 1, 1, 0.09))
    ctx.setLineWidth(mapR(6))
    ctx.strokePath()
    ctx.restoreGState()

    // Codex teal pill.
    let tealRect = mapRect(176, 290, 268, 136)
    ctx.saveGState()
    ctx.addPath(roundedRectPath(tealRect, radius: mapR(32)))
    ctx.clip()
    let tealGrad = makeGradient([
        (0.0, srgb(0x0a / 255.0, 0x7a / 255.0, 0x6b / 255.0)),
        (1.0, srgb(0x18 / 255.0, 0xbf / 255.0, 0xa6 / 255.0)),
    ])
    ctx.drawLinearGradient(tealGrad,
                           start: CGPoint(x: tealRect.minX, y: tealRect.midY),
                           end: CGPoint(x: tealRect.maxX, y: tealRect.midY),
                           options: [])
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(roundedRectPath(mapRect(208, 346, 164, 24), radius: mapR(12)))
    ctx.setFillColor(srgb(1, 1, 1, 0.90))
    ctx.fillPath()
    let c1 = mapRect(404 - 14, 358 - 14, 28, 28)
    ctx.setFillColor(srgb(0xa7 / 255.0, 1.0, 0xf1 / 255.0, 1))
    ctx.fillEllipse(in: c1)
    ctx.restoreGState()

    // Antigravity blue pill.
    let blueRect = mapRect(466, 290, 382, 136)
    ctx.saveGState()
    ctx.addPath(roundedRectPath(blueRect, radius: mapR(32)))
    ctx.clip()
    let blueGrad = makeGradient([
        (0.0, srgb(0x2e / 255.0, 0x4a / 255.0, 0xa8 / 255.0)),
        (1.0, srgb(0x58 / 255.0, 0x80 / 255.0, 0xff / 255.0)),
    ])
    ctx.drawLinearGradient(blueGrad,
                           start: CGPoint(x: blueRect.minX, y: blueRect.midY),
                           end: CGPoint(x: blueRect.maxX, y: blueRect.midY),
                           options: [])
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(roundedRectPath(mapRect(502, 330, 248, 22), radius: mapR(11)))
    ctx.setFillColor(srgb(1, 1, 1, 0.92))
    ctx.fillPath()
    ctx.addPath(roundedRectPath(mapRect(502, 368, 176, 18), radius: mapR(9)))
    ctx.setFillColor(srgb(0xc7 / 255.0, 0xd8 / 255.0, 1.0, 0.72))
    ctx.fillPath()
    let c2 = mapRect(804 - 14, 358 - 14, 28, 28)
    ctx.setFillColor(srgb(0xd9 / 255.0, 0xe5 / 255.0, 1.0, 1))
    ctx.fillEllipse(in: c2)
    ctx.restoreGState()

    // Subtle keyboard keycap rows underneath.
    let keyGrad = makeGradient([
        (0.0, srgb(0x26 / 255.0, 0x29 / 255.0, 0x30 / 255.0)),
        (1.0, srgb(0x16 / 255.0, 0x18 / 255.0, 0x1d / 255.0)),
    ])
    let keys: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (148, 514, 164, 148),
        (336, 514, 164, 148),
        (524, 514, 164, 148),
        (712, 514, 164, 148),
        (148, 688, 224, 148),
        (396, 688, 232, 148),
        (652, 688, 224, 148),
    ]
    for (kx, ky, kw, kh) in keys {
        let rect = mapRect(kx, ky, kw, kh)
        let path = roundedRectPath(rect, radius: mapR(28))
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(keyGrad,
                               start: CGPoint(x: rect.midX, y: rect.minY),
                               end: CGPoint(x: rect.midX, y: rect.maxY),
                               options: [])
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(srgb(1, 1, 1, 0.06))
        ctx.setLineWidth(mapR(4))
        ctx.strokePath()
        ctx.restoreGState()
    }

    return ctx.makeImage()!
}

func pngData(_ image: CGImage) throws -> Data {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    return data as Data
}

func appendBE32(_ value: UInt32, to data: inout Data) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

// Standard macOS ICNS PNG chunk OSTypes covering 16pt..512pt at 1x and 2x.
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024),
]

var rendered = [Int: Data]()
var body = Data()
for (tag, size) in entries {
    let png = try rendered[size] ?? {
        let data = try pngData(drawIcon(size: size))
        rendered[size] = data
        return data
    }()
    body.append(contentsOf: tag.utf8)
    appendBE32(UInt32(8 + png.count), to: &body)
    body.append(png)
}

var icns = Data("icns".utf8)
appendBE32(UInt32(8 + body.count), to: &icns)
icns.append(body)
try icns.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
SWIFT

bash scripts/swift.sh -swift-version 6 -warnings-as-errors \
    "$work/generate.swift" -framework CoreGraphics -framework ImageIO -framework UniformTypeIdentifiers \
    -o "$work/generate"

"$work/generate" "$out_path"
