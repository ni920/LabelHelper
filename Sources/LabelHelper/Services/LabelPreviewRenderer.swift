import AppKit
import CoreGraphics
import Foundation
import LabelCore

enum LabelPreviewRenderer {
    // Expand a complete printer byte at once. The high bit is the leftmost black dot.
    private static let grayBytes: [UInt64] = (0..<256).map { byte in
        var pixels: UInt64 = 0
        for bit in 0..<8 where byte & (0x80 >> bit) == 0 {
            pixels |= UInt64(255) << (bit * 8)
        }
        return pixels.littleEndian
    }

    static func image(from raster: LabelRaster) -> NSImage? {
        guard raster.width > 0,
              raster.height > 0,
              raster.bytesPerRow > 0,
              (raster.width - 1) / 8 < raster.bytesPerRow,
              raster.height <= raster.bitmap.count / raster.bytesPerRow,
              raster.bytesPerRow <= Int.max / 8 / raster.height else { return nil }

        let stride = raster.bytesPerRow * 8
        var gray = Data(count: stride * raster.height)
        gray.withUnsafeMutableBytes { pixels in
            raster.bitmap.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                for index in 0..<(raster.bytesPerRow * raster.height) {
                    pixels.storeBytes(of: grayBytes[Int(bytes[index])], toByteOffset: index * 8, as: UInt64.self)
                }
            }
        }
        guard let provider = CGDataProvider(data: gray as CFData),
              let image = CGImage(
                  width: raster.width,
                  height: raster.height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 8,
                  bytesPerRow: stride,
                  space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ) else {
            return nil
        }

        return NSImage(cgImage: image, size: NSSize(width: raster.width, height: raster.height))
    }
}
