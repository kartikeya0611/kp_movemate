#!/usr/bin/env swift
// Draws the app icon, a dumbbell in the app's colours, and writes it for both apps.
// Run from the repo's top folder: swift scripts/make-app-icon.swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: Int) -> CGColor {
    let parts = [16, 8, 0].map { CGFloat((hex >> $0) & 0xFF) / 255 }
    return CGColor(colorSpace: colorSpace, components: parts + [1])!
}

let accent = color(0xFF6A3D)
let onAccent = color(0x1A0700)

// No alpha channel: an app icon must not be transparent.
let context = CGContext(
    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.setFillColor(accent)
context.fill(CGRect(x: 0, y: 0, width: side, height: side))

context.setFillColor(onAccent)

// The plates, on the left and mirrored on the right. The shape is the same from above and below.
func plate(x: CGFloat, y: CGFloat, width: CGFloat, radius: CGFloat) {
    for left in [x, CGFloat(side) - x - width] {
        let rect = CGRect(x: left, y: y, width: width, height: CGFloat(side) - 2 * y)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }
}
plate(x: 152, y: 382, width: 80, radius: 24)
plate(x: 222, y: 322, width: 90, radius: 27)

// The bar, a little thicker in the middle than at the plates.
let bar = CGMutablePath()
bar.move(to: CGPoint(x: 302, y: 482))
bar.addQuadCurve(to: CGPoint(x: 393, y: 477), control: CGPoint(x: 347, y: 477))
bar.addLine(to: CGPoint(x: 631, y: 477))
bar.addQuadCurve(to: CGPoint(x: 722, y: 482), control: CGPoint(x: 677, y: 477))
bar.addLine(to: CGPoint(x: 722, y: 542))
bar.addQuadCurve(to: CGPoint(x: 631, y: 547), control: CGPoint(x: 677, y: 547))
bar.addLine(to: CGPoint(x: 393, y: 547))
bar.addQuadCurve(to: CGPoint(x: 302, y: 542), control: CGPoint(x: 347, y: 547))
bar.closeSubpath()
context.addPath(bar)
context.fillPath()

let image = context.makeImage()!
for folder in ["App", "Watch"] {
    let path = "\(folder)/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
    guard FileManager.default.fileExists(atPath: path),
          let file = CGImageDestinationCreateWithURL(
              URL(filePath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("Run this from the repo's top folder: can't write \(path)") }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { fatalError("Writing \(path) failed") }
    print("Wrote \(path)")
}
