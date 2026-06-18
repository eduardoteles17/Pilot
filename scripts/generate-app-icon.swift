#!/usr/bin/env swift

// Renders Pilot.app's macOS app icon at every size Asset Catalog wants.
//
// Usage:
//   swift scripts/generate-app-icon.swift
//
// Output: PNGs written into Pilot/Assets.xcassets/AppIcon.appiconset/.
// The Contents.json next to the PNGs lists the slot → filename mapping.

import AppKit
import SwiftUI

// MARK: - The icon

/// 1024×1024 master. Everything else is a CG resample of this.
struct AppIconView: View {
    var body: some View {
        ZStack {
            // macOS Big Sur+ squircle, blue → indigo gradient.
            RoundedRectangle(cornerRadius: 230, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.07, green: 0.55, blue: 1.00),
                            Color(red: 0.00, green: 0.20, blue: 0.62),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // Subtle top highlight so it doesn't look flat.
            RoundedRectangle(cornerRadius: 230, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.35), .white.opacity(0)],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 6
                )
                .blendMode(.plusLighter)

            // Glyph — the same av.remote.fill used in the menu bar, painted white.
            Image(systemName: "av.remote.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(.white)
                .padding(220)
                .shadow(color: .black.opacity(0.25), radius: 18, x: 0, y: 10)
        }
        .frame(width: 1024, height: 1024)
    }
}

// MARK: - Rendering

@MainActor
func renderMaster() -> CGImage {
    let renderer = ImageRenderer(content: AppIconView())
    renderer.scale = 1
    guard let image = renderer.cgImage else {
        fatalError("ImageRenderer produced no CGImage")
    }
    return image
}

func resample(_ image: CGImage, to side: Int) -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        | CGBitmapInfo.byteOrder32Big.rawValue
    guard let context = CGContext(
        data: nil,
        width: side,
        height: side,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Failed to make CGContext for \(side)x\(side)")
    }
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    guard let output = context.makeImage() else {
        fatalError("Failed to make image at \(side)x\(side)")
    }
    return output
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL, "public.png" as CFString, 1, nil
    ) else {
        fatalError("Failed to create destination at \(url.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to finalize PNG at \(url.path)")
    }
}

// MARK: - Slot table

struct Slot {
    let size: Int
    let scale: Int
    var pixelSide: Int { size * scale }
    var filename: String {
        scale == 1 ? "icon_\(size).png" : "icon_\(size)@\(scale)x.png"
    }
    var scaleString: String { "\(scale)x" }
    var sizeString: String { "\(size)x\(size)" }
}

let slots: [Slot] = [
    Slot(size: 16, scale: 1),
    Slot(size: 16, scale: 2),
    Slot(size: 32, scale: 1),
    Slot(size: 32, scale: 2),
    Slot(size: 128, scale: 1),
    Slot(size: 128, scale: 2),
    Slot(size: 256, scale: 1),
    Slot(size: 256, scale: 2),
    Slot(size: 512, scale: 1),
    Slot(size: 512, scale: 2),
]

let contentsJSON: String = {
    var entries: [String] = []
    for slot in slots {
        entries.append("""
            {
              "filename" : "\(slot.filename)",
              "idiom" : "mac",
              "scale" : "\(slot.scaleString)",
              "size" : "\(slot.sizeString)"
            }
        """)
    }
    return """
    {
      "images" : [
    \(entries.joined(separator: ",\n"))
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }

    """
}()

// MARK: - Run

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0])
    .resolvingSymlinksInPath()
let repoRoot = scriptURL
    .deletingLastPathComponent()  // scripts/
    .deletingLastPathComponent()  // repo root
let outDir = repoRoot
    .appendingPathComponent("Pilot")
    .appendingPathComponent("Assets.xcassets")
    .appendingPathComponent("AppIcon.appiconset")

try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

@MainActor
func run() {
    let master = renderMaster()

    // De-dupe by pixel side so we don't re-resample identical sizes.
    var rendered: [Int: CGImage] = [:]
    for slot in slots {
        if rendered[slot.pixelSide] == nil {
            rendered[slot.pixelSide] = (slot.pixelSide == 1024)
                ? master
                : resample(master, to: slot.pixelSide)
        }
    }

    for slot in slots {
        let image = rendered[slot.pixelSide]!
        let url = outDir.appendingPathComponent(slot.filename)
        writePNG(image, to: url)
        print("wrote \(slot.filename) (\(slot.pixelSide)×\(slot.pixelSide))")
    }

    let contentsURL = outDir.appendingPathComponent("Contents.json")
    try! contentsJSON.write(to: contentsURL, atomically: true, encoding: .utf8)
    print("wrote Contents.json")
}

MainActor.assumeIsolated { run() }
