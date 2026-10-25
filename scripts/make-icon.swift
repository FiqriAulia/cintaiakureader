#!/usr/bin/env swift
// Membuat PNG 1024×1024 untuk ikon aplikasi (gradasi teal + kelopak bunga sederhana; tidak memakai aset game).
import Foundation
import CoreGraphics
import CoreText
import ImageIO

let size = 1024
guard CommandLine.arguments.count > 1 else { print("pemakaian: make-icon.swift <out.png>"); exit(1) }
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let g = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let r = CGRect(x: 52, y: 52, width: 920, height: 920)
g.addPath(CGPath(roundedRect: r, cornerWidth: 210, cornerHeight: 210, transform: nil)); g.clip()
let grad = CGGradient(colorsSpace: cs, colors: [CGColor(red: 0.12, green: 0.45, blue: 0.45, alpha: 1), CGColor(red: 0.05, green: 0.22, blue: 0.27, alpha: 1)] as CFArray, locations: [0, 1])!
g.drawLinearGradient(grad, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 0, y: 0), options: [])
// lima kelopak
g.setFillColor(CGColor(red: 1, green: 0.86, blue: 0.9, alpha: 0.95))
let c = CGPoint(x: 512, y: 560)
for k in 0..<5 {
    let a = Double(k) * 2 * .pi / 5 + .pi / 2
    let p = CGPoint(x: c.x + CGFloat(cos(a)) * 185, y: c.y + CGFloat(sin(a)) * 185)
    g.fillEllipse(in: CGRect(x: p.x - 125, y: p.y - 125, width: 250, height: 250))
}
g.setFillColor(CGColor(red: 0.95, green: 0.75, blue: 0.3, alpha: 1)); g.fillEllipse(in: CGRect(x: c.x - 70, y: c.y - 70, width: 140, height: 140))
// huruf "M"
let font = CTFontCreateWithName("Georgia-Bold" as CFString, 250, nil)
let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(red: 1, green: 1, blue: 1, alpha: 0.95)]
let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, "M" as CFString, attrs as CFDictionary))
let b = CTLineGetBoundsWithOptions(line, [])
g.textPosition = CGPoint(x: 512 - b.width / 2 - b.minX, y: 150)
CTLineDraw(line, g)
let img = g.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, nil)
precondition(CGImageDestinationFinalize(dest))
