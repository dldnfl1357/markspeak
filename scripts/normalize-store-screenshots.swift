#!/usr/bin/env swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

private func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("\(message)\n".utf8))
  exit(1)
}

private func normalizedImage(at url: URL) -> CGImage {
  guard
    let source = CGImageSourceCreateWithURL(url as CFURL, nil),
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
  else {
    fail("Could not decode store screenshot: \(url.path)")
  }
  guard image.width > 0, image.height > 0 else {
    fail("Store screenshot has invalid dimensions: \(url.path)")
  }

  let bitmapInfo =
    CGImageAlphaInfo.noneSkipLast.rawValue |
    CGBitmapInfo.byteOrder32Big.rawValue
  guard
    let context = CGContext(
      data: nil,
      width: image.width,
      height: image.height,
      bitsPerComponent: 8,
      bytesPerRow: image.width * 4,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    )
  else {
    fail("Could not create an RGB screenshot context: \(url.path)")
  }

  let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
  context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
  context.fill(bounds)
  context.interpolationQuality = .none
  context.draw(image, in: bounds)
  guard let normalized = context.makeImage() else {
    fail("Could not flatten store screenshot alpha: \(url.path)")
  }
  return normalized
}

private func writePNG(_ image: CGImage, to url: URL) {
  let data = NSMutableData()
  guard
    let destination = CGImageDestinationCreateWithData(
      data,
      UTType.png.identifier as CFString,
      1,
      nil
    )
  else {
    fail("Could not create a PNG destination: \(url.path)")
  }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else {
    fail("Could not encode store screenshot: \(url.path)")
  }
  do {
    try (data as Data).write(to: url, options: .atomic)
  } catch {
    fail("Could not replace store screenshot atomically: \(url.path): \(error)")
  }
}

let paths = CommandLine.arguments.dropFirst()
guard !paths.isEmpty else {
  fail("Usage: normalize-store-screenshots.swift <screenshot.png> [...]")
}

for path in paths {
  let url = URL(fileURLWithPath: path)
  guard url.pathExtension.lowercased() == "png" else {
    fail("Store screenshot must be a PNG: \(url.path)")
  }
  guard FileManager.default.fileExists(atPath: url.path) else {
    fail("Store screenshot is missing: \(url.path)")
  }
  writePNG(normalizedImage(at: url), to: url)
}

print("Normalized \(paths.count) store screenshots to opaque sRGB PNG files.")
