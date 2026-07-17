#!/usr/bin/env swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let width = 1024
private let height = 500
private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
private let backgroundColor = makeColor(0x4056A1)
private let backgroundDarkColor = makeColor(0x35488E)
private let backgroundLightColor = makeColor(0x5269B2)
private let pageBackColor = makeColor(0xDDE3F7)
private let pageColor = makeColor(0xFCFCFF)
private let textColor = makeColor(0x26336E)
private let accentColor = makeColor(0xFFC857)

private func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("\(message)\n".utf8))
  exit(1)
}

private func makeColor(_ value: UInt32) -> CGColor {
  let red = CGFloat((value >> 16) & 0xFF) / 255
  let green = CGFloat((value >> 8) & 0xFF) / 255
  let blue = CGFloat(value & 0xFF) / 255
  guard let color = CGColor(
    colorSpace: colorSpace,
    components: [red, green, blue, 1]
  ) else {
    fail("Could not create a store graphic color.")
  }
  return color
}

private func makeContext() -> CGContext {
  let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue
    | CGBitmapInfo.byteOrder32Big.rawValue
  guard let context = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: width * 4,
    space: colorSpace,
    bitmapInfo: bitmapInfo
  ) else {
    fail("Could not create the 1024x500 store graphic context.")
  }
  context.setAllowsAntialiasing(true)
  context.setShouldAntialias(true)
  context.translateBy(x: 0, y: CGFloat(height))
  context.scaleBy(x: 1, y: -1)
  return context
}

private func fillRoundedRect(
  _ rect: CGRect,
  radius: CGFloat,
  color: CGColor,
  in context: CGContext
) {
  context.addPath(
    CGPath(
      roundedRect: rect,
      cornerWidth: radius,
      cornerHeight: radius,
      transform: nil
    )
  )
  context.setFillColor(color)
  context.fillPath()
}

private func drawBackground(in context: CGContext) {
  let canvas = CGRect(x: 0, y: 0, width: width, height: height)
  context.setFillColor(backgroundColor)
  context.fill(canvas)

  context.setFillColor(backgroundDarkColor)
  context.fillEllipse(in: CGRect(x: 22, y: 318, width: 248, height: 248))

  context.setFillColor(backgroundLightColor)
  context.fillEllipse(in: CGRect(x: 782, y: -112, width: 288, height: 288))

  context.setStrokeColor(backgroundLightColor)
  context.setLineWidth(18)
  context.strokeEllipse(in: CGRect(x: 72, y: 38, width: 88, height: 88))
}

private func drawDocument(in context: CGContext) {
  fillRoundedRect(
    CGRect(x: 188, y: 118, width: 286, height: 292),
    radius: 44,
    color: pageBackColor,
    in: context
  )
  fillRoundedRect(
    CGRect(x: 220, y: 88, width: 300, height: 318),
    radius: 48,
    color: pageColor,
    in: context
  )

  context.setFillColor(accentColor)
  context.fillEllipse(in: CGRect(x: 274, y: 145, width: 24, height: 24))

  context.setStrokeColor(textColor)
  context.setLineCap(.round)
  context.setLineWidth(24)
  context.move(to: CGPoint(x: 324, y: 157))
  context.addLine(to: CGPoint(x: 452, y: 157))
  context.strokePath()

  context.setLineWidth(20)
  for y in [226, 284, 342] as [CGFloat] {
    context.fillEllipse(in: CGRect(x: 274, y: y - 8, width: 16, height: 16))
    context.move(to: CGPoint(x: 320, y: y))
    context.addLine(to: CGPoint(x: 452, y: y))
    context.strokePath()
  }
}

private func drawSpeechWaves(in context: CGContext) {
  context.setStrokeColor(accentColor)
  context.setLineCap(.round)

  context.setLineWidth(30)
  context.move(to: CGPoint(x: 576, y: 191))
  context.addCurve(
    to: CGPoint(x: 576, y: 309),
    control1: CGPoint(x: 644, y: 220),
    control2: CGPoint(x: 644, y: 280)
  )
  context.strokePath()

  context.setLineWidth(38)
  context.move(to: CGPoint(x: 632, y: 142))
  context.addCurve(
    to: CGPoint(x: 632, y: 358),
    control1: CGPoint(x: 748, y: 192),
    control2: CGPoint(x: 748, y: 308)
  )
  context.strokePath()

  context.setLineWidth(44)
  context.move(to: CGPoint(x: 700, y: 92))
  context.addCurve(
    to: CGPoint(x: 700, y: 408),
    control1: CGPoint(x: 856, y: 162),
    control2: CGPoint(x: 856, y: 338)
  )
  context.strokePath()
}

private func renderFeatureGraphic() -> CGImage {
  let context = makeContext()
  drawBackground(in: context)
  drawDocument(in: context)
  drawSpeechWaves(in: context)
  guard let image = context.makeImage() else {
    fail("Could not render the Google Play feature graphic.")
  }
  return image
}

private func writePNG(_ image: CGImage, to url: URL) {
  do {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
  } catch {
    fail("Could not create the store graphic output directory: \(error)")
  }
  guard let destination = CGImageDestinationCreateWithURL(
    url as CFURL,
    UTType.png.identifier as CFString,
    1,
    nil
  ) else {
    fail("Could not create the store graphic PNG destination.")
  }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else {
    fail("Could not write \(url.path).")
  }
}

private let arguments = CommandLine.arguments
let outputRoot: URL
if arguments.count == 1 {
  outputRoot = URL(
    fileURLWithPath: FileManager.default.currentDirectoryPath,
    isDirectory: true
  )
} else if arguments.count == 3, arguments[1] == "--output-root" {
  outputRoot = URL(fileURLWithPath: arguments[2], isDirectory: true)
} else {
  fail("Usage: generate-store-graphics.swift [--output-root <repository-root>]")
}

let requiredFiles = ["store/assets/README.md", "store/metadata.json"]
for requiredFile in requiredFiles {
  let path = outputRoot.appendingPathComponent(requiredFile).path
  guard FileManager.default.fileExists(atPath: path) else {
    fail("Store graphic output root is not a MarkSpeak repository: missing \(requiredFile)")
  }
}

writePNG(
  renderFeatureGraphic(),
  to: outputRoot.appendingPathComponent(
    "store/assets/google-play-feature-graphic-1024x500.png"
  )
)

print("Generated the deterministic MarkSpeak Google Play feature graphic.")
