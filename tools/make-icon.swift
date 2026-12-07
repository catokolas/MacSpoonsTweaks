#!/usr/bin/env swift
// Draws the MacSpoonsTweaks app icon and writes tools/AppIcon.icns.
//
//   swift tools/make-icon.swift            # from the repo root
//
// The artwork is code so it can be tweaked and regenerated without an
// image editor: a macOS-style rounded square with an amber→orange
// gradient and the menu bar's `puzzlepiece.extension.fill` glyph in
// white, so the Dock and menu bar icons match. The generated .icns is
// committed; tools/build-app.sh copies it into the bundle.

import AppKit

let toolsDir = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory
    .appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
let output = toolsDir.appendingPathComponent("AppIcon.icns")

/// The menu bar glyph, tinted white, as a bitmap of roughly `side` points.
func glyph(side: CGFloat) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: side, weight: .bold)
        .applying(.init(paletteColors: [.white]))
    guard let symbol = NSImage(systemSymbolName: "puzzlepiece.extension.fill",
                               accessibilityDescription: nil)?
        .withSymbolConfiguration(config) else {
        FileHandle.standardError.write("SF Symbol not found\n".data(using: .utf8)!)
        exit(1)
    }
    return symbol
}

/// Render the icon at `px` × `px` pixels.
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Work in a 1024-point canvas regardless of output size.
    let s = CGFloat(px) / 1024
    ctx.scaleBy(x: s, y: s)

    // Apple's icon grid: 824×824 body centred in 1024, corner radius ~185,
    // leaving room for the drop shadow.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28,
                  color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [
            NSColor(srgbRed: 0.85, green: 0.33, blue: 0.10, alpha: 1).cgColor,
            NSColor(srgbRed: 0.98, green: 0.69, blue: 0.20, alpha: 1).cgColor,
        ] as CFArray,
        locations: [0, 1])!
    ctx.drawLinearGradient(
        gradient, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924),
        options: [])

    // The puzzle piece, fitted to ~560 pt and centred, with a soft shadow
    // so it lifts off the gradient.
    let image = glyph(side: 400)
    let fit: CGFloat = 560
    let scale = fit / max(image.size.width, image.size.height)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let rect = CGRect(x: 512 - size.width / 2, y: 512 - size.height / 2,
                      width: size.width, height: size.height)
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24,
                  color: NSColor.black.withAlphaComponent(0.25).cgColor)
    image.draw(in: rect)
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

// The sizes iconutil expects: 16…512 pt at 1× and 2×.
for pt in [16, 32, 128, 256, 512] {
    try render(pt).write(to: iconset.appendingPathComponent("icon_\(pt)x\(pt).png"))
    try render(pt * 2).write(to: iconset.appendingPathComponent("icon_\(pt)x\(pt)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
    FileHandle.standardError.write("iconutil failed\n".data(using: .utf8)!)
    exit(1)
}
print("Wrote \(output.path)")
