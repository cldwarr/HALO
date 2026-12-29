import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import libwebp

enum OutputFormat: String, CaseIterable {
  case png = "PNG"
  case jpeg = "JPEG"
  case webp = "WebP"
  case compressed = "Compress image"
}
actor FileTools {
  static let shared = FileTools()
  func convert(_ url: URL, as format: OutputFormat, folder: URL) throws -> URL {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: format == .compressed ? 1920 : 8192,
        ] as CFDictionary)
    else { throw CocoaError(.fileReadCorruptFile) }
    let ext = format == .png ? "png" : format == .webp ? "webp" : "jpg"
    let destination = folder.appending(
      path: String(url.deletingPathExtension().lastPathComponent.prefix(80)) + "-"
        + UUID().uuidString.prefix(8) + "." + ext)
    let w = image.width
    let h = image.height
    if format == .webp {
      guard
        let context = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = context.data
      else { throw CocoaError(.fileWriteUnknown) }
      context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      let bytes = data.assumingMemoryBound(to: UInt8.self)
      for i in stride(from: 0, to: w * h * 4, by: 4) where bytes[i + 3] != 255 && bytes[i + 3] != 0
      {
        for c in 0..<3 {
          bytes[i + c] = UInt8(clamping: Int(bytes[i + c]) * 255 / Int(bytes[i + 3]))
        }
      }
      var output: UnsafeMutablePointer<UInt8>?
      let length = WebPEncodeRGBA(bytes, Int32(w), Int32(h), Int32(w * 4), 86, &output)
      guard length > 0, let output else { throw CocoaError(.fileWriteUnknown) }
      defer { WebPFree(output) }
      try Data(bytes: output, count: length).write(to: destination, options: .withoutOverwriting)
    } else {
      let type: UTType = format == .png ? .png : .jpeg
      let data = NSMutableData()
      guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
      else { throw CocoaError(.fileWriteUnknown) }
      CGImageDestinationAddImage(
        dest, image,
        [kCGImageDestinationLossyCompressionQuality: format == .compressed ? 0.68 : 0.92]
          as CFDictionary)
      guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
      try (data as Data).write(to: destination, options: .withoutOverwriting)
    }
    return destination
  }
  func archive(_ urls: [URL], folder: URL) throws -> URL {
    let out = folder.appending(path: "HALO-" + UUID().uuidString.prefix(8) + ".zip")
    let stage = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    guard !urls.isEmpty,
      urls.allSatisfy({ !stage.path.hasPrefix($0.standardizedFileURL.path + "/") && $0.path != "/" }
      )
    else { throw CocoaError(.fileWriteUnknown) }
    try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: stage) }
    for (i, u) in urls.enumerated() {
      let name = u.lastPathComponent
      let copy = stage.appending(path: name)
      try FileManager.default.copyItem(
        at: u,
        to: FileManager.default.fileExists(atPath: copy.path)
          ? stage.appending(path: "\(i)-" + name) : copy)
    }
    _ = try MachineReader.run("/usr/bin/ditto", ["-c", "-k", stage.path, out.path])
    return out
  }
  func shots(in folder: URL) throws -> [URL] {
    let data = try MachineReader.run(
      "/usr/bin/mdfind", ["-onlyin", folder.path, "-0", "kMDItemIsScreenCapture == 1"])
    return String(decoding: data, as: UTF8.self).split(separator: "\0").map {
      URL(filePath: String($0))
    }.sorted {
      ((try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast)
        > ((try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast)
    }.prefix(12).map { $0 }
  }
}
struct ShotsCard: View {
  let shelf: Shelf
  let expanded: Bool
  @AppStorage("shotsDirectory") var folder = ""
  @State private var items: [ShelfItem] = []
  @State private var nonce = 0
  var body: some View {
    VStack(alignment: .leading) {
      if expanded || folder.isEmpty {
        HStack {
          Button("Screenshot folder") {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.begin {
              if $0 == .OK, let url = panel.url {
                folder = url.path
                nonce += 1
              }
            }
          }
          if !folder.isEmpty { Button("Refresh") { nonce += 1 } }
        }
      }
      if !items.isEmpty {
        ScrollView(.horizontal) {
          HStack {
            ForEach(items) { item in
              Button {
                shelf.show(item.url)
              } label: {
                Thumbnail(item: item, side: expanded ? 92 : 52)
              }.buttonStyle(.plain)
                .onDrag { NSItemProvider(object: item.url as NSURL) }
                .contextMenu { Button("Add to shelf") { shelf.add([item.url]) } }
            }
          }
        }
      } else if !folder.isEmpty {
        Text("No indexed screenshots").foregroundStyle(.secondary)
      }
    }.task(id: folder + String(nonce)) {
      guard !folder.isEmpty else { return }
      let next = try? await FileTools.shared.shots(in: URL(filePath: folder))
      if !Task.isCancelled { items = (next ?? []).map { ShelfItem($0) } }
    }
  }
}
