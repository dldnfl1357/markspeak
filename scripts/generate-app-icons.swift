#!/usr/bin/env swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
private let backgroundColor = makeColor(0x4056A1)
private let pageColor = makeColor(0xFCFCFF)
private let textColor = makeColor(0x26336E)
private let accentColor = makeColor(0xFFC857)

private struct IconTarget {
  let path: String
  let size: Int
}

private enum IconCanvas {
  case opaqueSquare
  case alphaSquare
  case alphaCircle

  var usesAlpha: Bool {
    self != .opaqueSquare
  }

  var clipsToCircle: Bool {
    self == .alphaCircle
  }
}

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
    fail("Could not create an app icon color.")
  }
  return color
}

private func makeContext(size: Int, alpha: Bool) -> CGContext {
  let alphaInfo: CGImageAlphaInfo = alpha ? .premultipliedLast : .noneSkipLast
  let bitmapInfo = alphaInfo.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
  guard let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: bitmapInfo
  ) else {
    fail("Could not create a \(size)x\(size) app icon context.")
  }
  context.setAllowsAntialiasing(true)
  context.setShouldAntialias(true)
  return context
}

private func drawMark(in context: CGContext, size: Int) {
  let scale = CGFloat(size) / 1024
  func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: x * scale, y: y * scale)
  }

  let page = CGRect(
    x: 218 * scale,
    y: 210 * scale,
    width: 420 * scale,
    height: 604 * scale
  )
  let pagePath = CGPath(
    roundedRect: page,
    cornerWidth: 70 * scale,
    cornerHeight: 70 * scale,
    transform: nil
  )
  context.addPath(pagePath)
  context.setFillColor(pageColor)
  context.fillPath()

  context.setStrokeColor(textColor)
  context.setLineCap(.round)
  context.setLineWidth(46 * scale)
  for y in [415, 512, 609] as [CGFloat] {
    context.move(to: point(292, y))
    context.addLine(to: point(536, y))
    context.strokePath()
  }

  context.setStrokeColor(accentColor)
  context.setLineWidth(54 * scale)
  context.move(to: point(686, 409))
  context.addCurve(
    to: point(686, 615),
    control1: point(748, 461),
    control2: point(748, 563)
  )
  context.strokePath()

  context.setLineWidth(58 * scale)
  context.move(to: point(733, 354))
  context.addCurve(
    to: point(733, 670),
    control1: point(842, 438),
    control2: point(842, 586)
  )
  context.strokePath()
}

private func renderIcon(size: Int, canvasStyle: IconCanvas) -> CGImage {
  let context = makeContext(size: size, alpha: canvasStyle.usesAlpha)
  let canvas = CGRect(x: 0, y: 0, width: size, height: size)
  if canvasStyle.clipsToCircle {
    context.clear(canvas)
  }
  context.translateBy(x: 0, y: CGFloat(size))
  context.scaleBy(x: 1, y: -1)
  if canvasStyle.clipsToCircle {
    context.addEllipse(in: canvas)
    context.clip()
  }
  context.setFillColor(backgroundColor)
  context.fill(canvas)
  drawMark(in: context, size: size)
  guard let image = context.makeImage() else {
    fail("Could not render a \(size)x\(size) app icon.")
  }
  return image
}

private func renderLaunchImage(size: Int) -> CGImage {
  let context = makeContext(size: size, alpha: true)
  let canvas = CGRect(x: 0, y: 0, width: size, height: size)
  context.clear(canvas)
  context.translateBy(x: 0, y: CGFloat(size))
  context.scaleBy(x: 1, y: -1)
  let cornerRadius = CGFloat(size) * 0.22
  context.addPath(
    CGPath(
      roundedRect: canvas,
      cornerWidth: cornerRadius,
      cornerHeight: cornerRadius,
      transform: nil
    )
  )
  context.clip()
  context.setFillColor(backgroundColor)
  context.fill(canvas)
  drawMark(in: context, size: size)
  guard let image = context.makeImage() else {
    fail("Could not render a \(size)x\(size) launch image.")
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
    fail("Could not create the app icon output directory: \(error)")
  }
  guard let destination = CGImageDestinationCreateWithURL(
    url as CFURL,
    UTType.png.identifier as CFString,
    1,
    nil
  ) else {
    fail("Could not create the PNG destination for \(url.path).")
  }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else {
    fail("Could not write \(url.path).")
  }
}

private let iosTargets = [
  IconTarget(path: "Icon-App-20x20@1x.png", size: 20),
  IconTarget(path: "Icon-App-20x20@2x.png", size: 40),
  IconTarget(path: "Icon-App-20x20@3x.png", size: 60),
  IconTarget(path: "Icon-App-29x29@1x.png", size: 29),
  IconTarget(path: "Icon-App-29x29@2x.png", size: 58),
  IconTarget(path: "Icon-App-29x29@3x.png", size: 87),
  IconTarget(path: "Icon-App-40x40@1x.png", size: 40),
  IconTarget(path: "Icon-App-40x40@2x.png", size: 80),
  IconTarget(path: "Icon-App-40x40@3x.png", size: 120),
  IconTarget(path: "Icon-App-60x60@2x.png", size: 120),
  IconTarget(path: "Icon-App-60x60@3x.png", size: 180),
  IconTarget(path: "Icon-App-76x76@1x.png", size: 76),
  IconTarget(path: "Icon-App-76x76@2x.png", size: 152),
  IconTarget(path: "Icon-App-83.5x83.5@2x.png", size: 167),
  IconTarget(path: "Icon-App-1024x1024@1x.png", size: 1024),
]

private let androidDensities: [(name: String, size: Int)] = [
  ("mdpi", 48),
  ("hdpi", 72),
  ("xhdpi", 96),
  ("xxhdpi", 144),
  ("xxxhdpi", 192),
]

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
  fail("Usage: generate-app-icons.swift [--output-root <repository-root>]")
}

let requiredProjectFiles = [
  "app/android/app/src/main/AndroidManifest.xml",
  "app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json",
]
for requiredProjectFile in requiredProjectFiles {
  let path = outputRoot.appendingPathComponent(requiredProjectFile).path
  guard FileManager.default.fileExists(atPath: path) else {
    fail("App icon output root is not a MarkSpeak repository: missing \(requiredProjectFile)")
  }
}

let iosDirectory = outputRoot.appendingPathComponent(
  "app/ios/Runner/Assets.xcassets/AppIcon.appiconset",
  isDirectory: true
)
for target in iosTargets {
  writePNG(
    renderIcon(size: target.size, canvasStyle: .opaqueSquare),
    to: iosDirectory.appendingPathComponent(target.path)
  )
}

let launchImageDirectory = outputRoot.appendingPathComponent(
  "app/ios/Runner/Assets.xcassets/LaunchImage.imageset",
  isDirectory: true
)
for target in [
  IconTarget(path: "LaunchImage.png", size: 96),
  IconTarget(path: "LaunchImage@2x.png", size: 192),
  IconTarget(path: "LaunchImage@3x.png", size: 288),
] {
  writePNG(
    renderLaunchImage(size: target.size),
    to: launchImageDirectory.appendingPathComponent(target.path)
  )
}

for density in androidDensities {
  let directory = outputRoot.appendingPathComponent(
    "app/android/app/src/main/res/mipmap-\(density.name)",
    isDirectory: true
  )
  writePNG(
    renderIcon(size: density.size, canvasStyle: .opaqueSquare),
    to: directory.appendingPathComponent("ic_launcher.png")
  )
  writePNG(
    renderIcon(size: density.size, canvasStyle: .alphaCircle),
    to: directory.appendingPathComponent("ic_launcher_round.png")
  )
}

writePNG(
  renderIcon(size: 1024, canvasStyle: .opaqueSquare),
  to: outputRoot.appendingPathComponent("store/assets/app-icon-1024.png")
)

writePNG(
  renderIcon(size: 512, canvasStyle: .alphaSquare),
  to: outputRoot.appendingPathComponent("store/assets/google-play-icon-512.png")
)

print("Generated MarkSpeak app icons from the deterministic CoreGraphics source.")
