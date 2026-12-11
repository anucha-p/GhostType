// Generates GhostType's icons with CoreGraphics (no dependencies).
//
//   swift generate_icon.swift
//
// Writes:
//   icon.png                         1024px preview of the app icon
//   MyIcon.iconset/ + AppIcon.icns   app icon at every size macOS uses
//   MenuBarIcon.png / @2x            monochrome template image for the menu bar

import AppKit
import CoreGraphics

// MARK: - Palette

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

let bgTop = rgb(0x3B2F9E)
let bgBottom = rgb(0x15123A)
let glow = rgb(0x8F7BFF, 0.55)
let ink = rgb(0x1A1640)
let accent = rgb(0x5B47E0)

// MARK: - Shapes (all in a 1024 × 1024 space, y up)

/// A classic ghost: dome top, straight sides, three scallops along the bottom.
func ghostPath(centerX cx: CGFloat, top: CGFloat, width w: CGFloat, height h: CGFloat) -> CGPath {
    let r = w / 2
    let left = cx - r, right = cx + r
    let bottom = top - h
    let path = CGMutablePath()
    path.move(to: CGPoint(x: left, y: top - r))
    path.addArc(center: CGPoint(x: cx, y: top - r), radius: r,
                startAngle: .pi, endAngle: 0, clockwise: true)
    path.addLine(to: CGPoint(x: right, y: bottom))
    // Scallops from right to left; each bulges below the baseline, meeting in points.
    let scallops = 3
    let step = w / CGFloat(scallops)
    let depth = h * 0.13
    for i in 0..<scallops {
        let x0 = right - CGFloat(i) * step
        let x1 = x0 - step
        path.addCurve(to: CGPoint(x: x1, y: bottom),
                      control1: CGPoint(x: x0 - step * 0.05, y: bottom - depth),
                      control2: CGPoint(x: x1 + step * 0.05, y: bottom - depth))
    }
    path.addLine(to: CGPoint(x: left, y: top - r))
    path.closeSubpath()
    return path
}

/// Shadow offset/blur are in device pixels (they ignore the CTM), so scale them to the icon size.
func setShadow(_ ctx: CGContext, dy: CGFloat, blur: CGFloat, color: CGColor) {
    let k = ctx.ctm.a
    ctx.setShadow(offset: CGSize(width: 0, height: dy * k), blur: blur * k, color: color)
}

func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// MARK: - App icon

func drawAppIcon(in ctx: CGContext) {
    let space = CGColorSpaceCreateDeviceRGB()

    // Background squircle on Apple's macOS icon grid: 824pt body, 100pt margin.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = roundedRect(body, radius: 185)

    // Drop shadow under the body
    ctx.saveGState()
    setShadow(ctx, dy: -12, blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(bodyPath)
    ctx.setFillColor(bgBottom)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let bg = CGGradient(colorsSpace: space, colors: [bgTop, bgBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // Soft glow behind the ghost
    let glowGrad = CGGradient(colorsSpace: space, colors: [glow, rgb(0x8F7BFF, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glowGrad, startCenter: CGPoint(x: 470, y: 560), startRadius: 0,
                           endCenter: CGPoint(x: 470, y: 560), endRadius: 380, options: [])

    // Subtle top highlight
    let sheen = CGGradient(colorsSpace: space,
                           colors: [rgb(0xFFFFFF, 0.10), rgb(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 640), options: [])
    ctx.restoreGState()

    // Ghost
    let ghost = ghostPath(centerX: 450, top: 790, width: 380, height: 450)
    ctx.saveGState()
    setShadow(ctx, dy: -10, blur: 30, color: rgb(0x0B0820, 0.45))
    ctx.addPath(ghost)
    ctx.setFillColor(rgb(0xE6E1FF)) // matches the gradient's midtone so edges don't fringe
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(ghost)
    ctx.clip()
    let ghostShade = CGGradient(colorsSpace: space,
                                colors: [rgb(0xFFFFFF), rgb(0xD9D3FF)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(ghostShade, start: CGPoint(x: 450, y: 790), end: CGPoint(x: 450, y: 300), options: [])
    ctx.restoreGState()

    // Eyes
    ctx.setFillColor(ink)
    for x in [388.0, 512.0] {
        ctx.fillEllipse(in: CGRect(x: x - 30, y: 560, width: 60, height: 82))
        ctx.saveGState()
        ctx.setFillColor(rgb(0xFFFFFF, 0.9))
        ctx.fillEllipse(in: CGRect(x: x - 6, y: 612, width: 20, height: 20)) // catchlight
        ctx.restoreGState()
    }

    // ⌘ keycap, overlapping the ghost's lower right
    let cap = CGRect(x: 560, y: 196, width: 268, height: 268)
    let capPath = roundedRect(cap, radius: 58)
    ctx.saveGState()
    setShadow(ctx, dy: -14, blur: 26, color: rgb(0x0B0820, 0.5))
    ctx.addPath(capPath)
    ctx.setFillColor(rgb(0xBDB4F5))
    ctx.fillPath()
    ctx.restoreGState()
    // Key top (inset, lighter) — gives the keycap its depth
    let top = CGRect(x: cap.minX + 18, y: cap.minY + 34, width: cap.width - 36, height: cap.height - 50)
    ctx.saveGState()
    ctx.addPath(roundedRect(top, radius: 44))
    ctx.clip()
    let capGrad = CGGradient(colorsSpace: space,
                             colors: [rgb(0xFFFFFF), rgb(0xEAE6FF)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(capGrad, start: CGPoint(x: 0, y: top.maxY), end: CGPoint(x: 0, y: top.minY), options: [])
    ctx.restoreGState()

    // ⌘ glyph
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    let font = NSFont.systemFont(ofSize: 150, weight: .semibold)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(cgColor: accent)!]
    let glyph = NSAttributedString(string: "⌘", attributes: attrs)
    let size = glyph.size()
    glyph.draw(at: CGPoint(x: top.midX - size.width / 2, y: top.midY - size.height / 2 + 4))
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: - Menu bar template (black + alpha; macOS tints it)

func drawMenuBarIcon(in ctx: CGContext) {
    // Drawn in a 1024 space, scaled to 18pt by the caller.
    let ghost = ghostPath(centerX: 512, top: 990, width: 740, height: 820)
    ctx.addPath(ghost)
    ctx.setFillColor(rgb(0x000000))
    ctx.fillPath()
    // Punch out the eyes
    ctx.setBlendMode(.clear)
    for x in [384.0, 640.0] {
        ctx.fillEllipse(in: CGRect(x: x - 70, y: 560, width: 140, height: 196))
    }
    ctx.setBlendMode(.normal)
}

// MARK: - Rendering

func render(pixels: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    let scale = CGFloat(pixels) / 1024
    ctx.scaleBy(x: scale, y: scale)
    draw(ctx)
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to path: String) {
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let fm = FileManager.default
writePNG(render(pixels: 1024, drawAppIcon), to: "icon.png")

let iconset = "MyIcon.iconset"
try? fm.removeItem(atPath: iconset)
try! fm.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    writePNG(render(pixels: base, drawAppIcon), to: "\(iconset)/icon_\(base)x\(base).png")
    writePNG(render(pixels: base * 2, drawAppIcon), to: "\(iconset)/icon_\(base)x\(base)@2x.png")
}

writePNG(render(pixels: 18, drawMenuBarIcon), to: "MenuBarIcon.png")
writePNG(render(pixels: 36, drawMenuBarIcon), to: "MenuBarIcon@2x.png")

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset, "-o", "AppIcon.icns"]
try! iconutil.run()
iconutil.waitUntilExit()
print(iconutil.terminationStatus == 0 ? "✅ Icons generated" : "❌ iconutil failed")
