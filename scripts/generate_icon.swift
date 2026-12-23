#!/usr/bin/env swift
// Draws the app icon: piano keys in the macOS icon shape, one of them pressed and glowing.
//
//   swift scripts/generate_icon.swift [appiconset-folder] [master.png]
//
// Each size is drawn on its own. At 16 and 32 px the keys sit on whole pixels, so they stay sharp.
import AppKit
import SwiftUI

let arguments = CommandLine.arguments
let outputFolder = URL(filePath: arguments.count > 1 ? arguments[1] : "MIDIStudio/Resources/Assets.xcassets/AppIcon.appiconset")
let masterFile = URL(filePath: arguments.count > 2 ? arguments[2] : "design/icon-1024.png")

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: srgb, components: [
        CGFloat(hex >> 16 & 0xFF) / 255, CGFloat(hex >> 8 & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha
    ])!
}

/// Where the keys are, on a 1024-unit canvas with its origin at the top left.
struct Keyboard {
    var blackCenters: [CGFloat] = [300, 512, 724]
    var blackWidth: CGFloat = 126
    var blackBottom: CGFloat = 508
    var gaps: [CGFloat] = [306, 512, 718]
    var gapWidth: CGFloat = 7
    /// The front edges of the white keys and of the pressed one.
    var edge: CGFloat = 806
    var pressedEdge: CGFloat = 858
    /// Whether there's room for bevels and reflections.
    var isDetailed = true

    init(pixels: Int) {
        if pixels <= 16 {
            blackCenters = [320, 512, 704]
            blackWidth = 128
            blackBottom = 512
            gaps = [320, 512, 704]
            gapWidth = 14
            edge = 832
            pressedEdge = 880
            isDetailed = false
        } else if pixels <= 32 {
            blackCenters = [288, 512, 736]
            blackWidth = 128
            blackBottom = 512
            gaps = [304, 512, 720]
            gapWidth = 14
            edge = 800
            pressedEdge = 864
        }
    }
}

func render(pixels: Int) -> Data {
    let keys = Keyboard(pixels: pixels)
    let scale = CGFloat(pixels) / 1024
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)

    // MARK: Drawing helpers

    func clipped(to path: CGPath, _ draw: () -> Void) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        draw()
        context.restoreGState()
    }
    /// A gradient along a line. The first and last colors go on past its ends.
    func gradient(_ stops: [(CGFloat, CGColor)], from start: CGPoint, to end: CGPoint) {
        let gradient = CGGradient(colorsSpace: srgb, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func fill(_ path: CGPath, from top: CGFloat, to bottom: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        clipped(to: path) { gradient(stops, from: CGPoint(x: 0, y: top), to: CGPoint(x: 0, y: bottom)) }
    }
    /// Only the blurred silhouette of a path. Shadows ignore the transform, so they're scaled here, and the path itself
    /// is drawn far outside the picture.
    func glow(_ path: CGPath, _ color: CGColor, blur: CGFloat, y: CGFloat = 0, evenOdd: Bool = false) {
        let away: CGFloat = 4096
        context.saveGState()
        context.setShadow(offset: CGSize(width: away * scale, height: -y * scale), blur: blur * scale, color: color)
        context.translateBy(x: -away, y: 0)
        context.addPath(path)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillPath(using: evenOdd ? .evenOdd : .winding)
        context.restoreGState()
    }
    /// Shade or light along the inside of a path's edge.
    func innerGlow(_ path: CGPath, _ color: CGColor, blur: CGFloat, y: CGFloat = 0) {
        let outside = CGMutablePath()
        outside.addRect(CGRect(x: -1000, y: -1000, width: 3024, height: 3024))
        outside.addPath(path)
        clipped(to: path) { glow(outside, color, blur: blur, y: y, evenOdd: true) }
    }
    /// A line along the inside of a path's edge, with a vertical gradient.
    func rim(_ path: CGPath, width: CGFloat, from top: CGFloat, to bottom: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        let line = path.copy(strokingWithWidth: width * 2, lineCap: .butt, lineJoin: .round, miterLimit: 10)
        clipped(to: path) { fill(line, from: top, to: bottom, stops) }
    }
    func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        Path(roundedRect: rect, cornerRadius: radius, style: .continuous).cgPath
    }

    // MARK: The keys' shapes

    let shape = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 185.4)
    // The tops of the white keys together, with the icon's round corners; their fronts show below.
    let tops = rounded(CGRect(x: 105, y: -600, width: 814, height: keys.edge + 600), 132)
    let half = keys.gapWidth / 2
    let edges: [CGFloat] = [0] + keys.gaps + [1024]
    let columns = (0..<4).map { CGRect(x: edges[$0] + half, y: -100, width: edges[$0 + 1] - edges[$0] - 2 * half, height: 1200) }
    let pressedIndex = 2
    let whiteColumns = columns.indices.filter { $0 != pressedIndex }.map { columns[$0] }
    let whiteTops = whiteColumns.map { column in
        tops.intersection(rounded(CGRect(x: column.minX, y: -100, width: column.width, height: keys.edge + 100), 14))
    }
    let pressedColumn = columns[pressedIndex]
    let pressedTop = rounded(CGRect(x: pressedColumn.minX, y: -100, width: pressedColumn.width, height: keys.pressedEdge + 100), 22)
    let blackKeys = keys.blackCenters.map { center in
        rounded(CGRect(x: center - keys.blackWidth / 2, y: -100, width: keys.blackWidth, height: keys.blackBottom + 100), keys.isDetailed ? 12 : 0)
    }
    let allBlackKeys = CGMutablePath()
    blackKeys.forEach { allBlackKeys.addPath($0) }

    context.addPath(shape)
    context.clip()
    context.setFillColor(color(0x1A1513))
    context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))

    // MARK: White keys

    for (column, top) in zip(whiteColumns, whiteTops) {
        fill(CGPath(rect: column, transform: nil), from: 640, to: 924, [(0, color(0xCFCACB)), (0.6, color(0xB4AEAF)), (1, color(0x928B8C))])
        if keys.isDetailed {
            // The edge is round, so its light runs a little way down the front.
            clipped(to: CGPath(rect: column, transform: nil)) {
                glow(top, color(0x7C7476, 0.55), blur: 34, y: 26)
                glow(top, color(0xE2DDDE), blur: 12, y: 13)
            }
        }
        fill(top, from: 100, to: keys.edge, [(0, color(0xDDD9DA)), (0.55, color(0xE9E6E7)), (1, color(0xF3F0F2))])
        guard keys.isDetailed else { continue }
        innerGlow(top, color(0x6E6468, 0.35), blur: 22)
        // Shade just before the edge, and the light on it.
        innerGlow(top, color(0xA39A9D, 0.30), blur: 40, y: -18)
        innerGlow(top, color(0xFFFFFF, 0.9), blur: 15, y: -9)
    }

    // MARK: The pressed key

    fill(CGPath(rect: pressedColumn, transform: nil), from: keys.pressedEdge - 10, to: 924,
         [(0, color(0xFF8A3C)), (0.45, color(0xD98563)), (1, color(0xA87F74))])
    if keys.isDetailed {
        clipped(to: CGPath(rect: pressedColumn, transform: nil)) { glow(pressedTop, color(0xFF7426), blur: 12, y: 16) }
    }
    fill(pressedTop, from: 100, to: keys.pressedEdge, keys.isDetailed
        ? [(0, color(0xEE5E58)), (0.4, color(0xF94A3C)), (0.62, color(0xFF5238)), (0.85, color(0xFF6C30)), (1, color(0xFF8A34))]
        : [(0, color(0xEE5E58)), (0.4, color(0xFB4C3C)), (0.62, color(0xFF5737)), (0.82, color(0xFF8A36)), (1, color(0xFFC860))])
    if keys.isDetailed {
        // It sits lower than its neighbors, so their sides shade it.
        innerGlow(pressedTop, color(0x9C1A08, 0.6), blur: 24)
        // Light from inside, strongest in the middle of the front edge.
        clipped(to: pressedTop) {
            context.translateBy(x: pressedColumn.midX, y: keys.pressedEdge + 70)
            context.scaleBy(x: 0.88, y: 1)
            let light = CGGradient(colorsSpace: srgb, colors: [color(0xFFF0A0), color(0xFFD468, 0.95), color(0xFFA63C, 0.75), color(0xFF7A34, 0)] as CFArray,
                                   locations: [0, 0.26, 0.48, 1])!
            context.drawRadialGradient(light, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 320, options: [])
        }
        rim(pressedTop, width: 6, from: keys.pressedEdge - 70, to: keys.pressedEdge, [(0, color(0xFFB060, 0)), (0.7, color(0xFFD080, 0.35)), (1, color(0xFFF2B8, 0.95))])
    }

    // Its light on the keys beside it, over their tops and fronts.
    let light = rounded(CGRect(x: pressedColumn.minX - 4, y: 640, width: pressedColumn.width + 8, height: 250), 30)
    for column in whiteColumns {
        clipped(to: CGPath(rect: column, transform: nil)) {
            glow(light, color(0xFF8038, 0.62), blur: 110)
            glow(light, color(0xFF9A50, 0.6), blur: 34)
        }
    }

    // MARK: Black keys

    for column in columns {
        clipped(to: CGPath(rect: column, transform: nil)) {
            glow(allBlackKeys, color(0x1A0F10, keys.isDetailed ? 0.6 : 0.35), blur: keys.isDetailed ? 34 : 20, y: 10)
        }
    }
    for (center, key) in zip(keys.blackCenters, blackKeys) {
        let box = CGRect(x: center - keys.blackWidth / 2, y: 100, width: keys.blackWidth, height: keys.blackBottom - 100)
        guard keys.isDetailed else {
            fill(key, from: 100, to: keys.blackBottom, [(0, color(0x161517)), (0.75, color(0x3D3942)), (1, color(0x161517))])
            continue
        }
        // The sides slope down from the top of the key; the front is a steeper slope.
        clipped(to: key) {
            gradient([(0, color(0x0B0A0B)), (0.10, color(0x2D2B2D)), (0.17, color(0x4C494B)), (0.22, color(0x1B1A1B)),
                      (0.78, color(0x1B1A1B)), (0.83, color(0x4C494B)), (0.90, color(0x2D2B2D)), (1, color(0x0B0A0B))],
                     from: CGPoint(x: box.minX, y: 0), to: CGPoint(x: box.maxX, y: 0))
        }
        let front = CGMutablePath()
        front.addLines(between: [CGPoint(x: box.minX + 26, y: box.maxY - 84), CGPoint(x: box.maxX - 26, y: box.maxY - 84),
                                 CGPoint(x: box.maxX - 6, y: box.maxY), CGPoint(x: box.minX + 6, y: box.maxY)])
        front.closeSubpath()
        clipped(to: key) { fill(front, from: box.maxY - 76, to: box.maxY, [(0, color(0x5A5658)), (0.35, color(0x343133)), (1, color(0x0D0C0C))]) }

        let top = rounded(CGRect(x: box.minX + 19, y: -100, width: box.width - 38, height: box.maxY - 70 + 100), 34)
        fill(top, from: 100, to: box.maxY - 70, [(0, color(0x191819)), (0.3, color(0x2B292C)), (0.65, color(0x5C5662)), (1, color(0xA9A1AF))])
        // The polished rim, brightest at the front.
        rim(top, width: 3.5, from: 180, to: box.maxY - 70, [(0, color(0xFFFFFF, 0.05)), (0.7, color(0xE6DEEC, 0.25)), (1, color(0xF6F2FA, 0.75))])
    }

    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

// The names the asset catalog's Contents.json lists.
for points in [16, 32, 128, 256, 512] {
    try render(pixels: points).write(to: outputFolder.appending(path: "icon_\(points)x\(points).png"))
    try render(pixels: points * 2).write(to: outputFolder.appending(path: "icon_\(points)x\(points)@2x.png"))
}
try render(pixels: 1024).write(to: masterFile)
print("Wrote the icon to \(outputFolder.path(percentEncoded: false)) and \(masterFile.lastPathComponent)")
