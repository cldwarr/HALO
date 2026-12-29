import ImageIO
import SwiftUI

final class ClipArchive: Sendable {
  let folder: URL
  private let queue = DispatchQueue(label: "local.halo.clipboard", qos: .utility)
  private var file: URL { folder.appending(path: "History.plist") }
  init(folder: URL) { self.folder = folder }
  func flush() { queue.sync {} }
  func load(_ callback: @escaping @MainActor @Sendable ([Clip]?) -> Void) {
    queue.async { [self] in
      let result: [Clip]?
      do {
        if FileManager.default.fileExists(atPath: file.path) {
          guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= 26 * 1024 * 1024
          else { throw CocoaError(.fileReadTooLarge) }
          let items = try PropertyListDecoder().decode([Clip].self, from: Data(contentsOf: file))
          result = items.filter {
            [NSPasteboard.PasteboardType.fileURL, .URL, .string, .png, .tiff].contains($0.type)
              && $0.data.count <= 8 * 1024 * 1024
          }
        } else {
          result = []
        }
      } catch { result = nil }
      Task { @MainActor in callback(result) }
    }
  }
  func write(_ items: [Clip], completion: @escaping @MainActor @Sendable (Bool) -> Void) {
    queue.async { [self] in
      do {
        let manager = FileManager.default
        if items.isEmpty {
          if manager.fileExists(atPath: file.path) { try manager.removeItem(at: file) }
        } else {
          try manager.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
          var path = folder
          var flags = URLResourceValues()
          flags.isExcludedFromBackup = true
          try path.setResourceValues(flags)
          try PropertyListEncoder().encode(items).write(to: file, options: .atomic)
          try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        }
        Task { @MainActor in completion(false) }
      } catch { Task { @MainActor in completion(true) } }
    }
  }
}
extension Clip {
  var colorValue: Int? {
    let s = label.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.lowercased().hasPrefix("rgb("), s.last == ")" {
      let parts = s.dropFirst(4).dropLast().split(separator: ",", omittingEmptySubsequences: false)
      let values = parts.compactMap { UInt8($0.trimmingCharacters(in: .whitespaces)) }
      if parts.count == 3 && values.count == 3 { return values.reduce(0) { ($0 << 8) | Int($1) } }
    }
    guard s.first == "#", s.count == 7 || s.count == 4 else { return nil }
    let hex = String(s.dropFirst())
    return Int(
      hex.count == 3 ? hex.map { String(repeating: String($0), count: 2) }.joined() : hex, radix: 16
    )
  }
  var symbol: String {
    if type == .fileURL { return "doc" }
    if type == .URL || label.hasPrefix("https://") || label.hasPrefix("http://") { return "link" }
    if ["func ", "let ", "const ", "class ", "def ", "import ", "=>", "</", "#!/", "{\n"].contains(
      where: label.contains)
    {
      return "chevron.left.forwardslash.chevron.right"
    }
    return "text.alignleft"
  }
}
struct ClipIcon: View {
  static let cache: NSCache<NSUUID, CGImage> = {
    let store = NSCache<NSUUID, CGImage>()
    store.countLimit = 32
    store.totalCostLimit = 512 * 1024
    return store
  }()
  let clip: Clip
  @State private var thumbnail: CGImage?
  var body: some View {
    Group {
      if clip.type == .png || clip.type == .tiff {
        Group {
          if let thumbnail {
            Image(decorative: thumbnail, scale: 2).resizable().scaledToFill()
          } else {
            Image(systemName: "photo")
          }
        }.clipShape(.rect(cornerRadius: 4)).task(id: clip.id) {
          if let hit = Self.cache.object(forKey: clip.id as NSUUID) {
            thumbnail = hit
            return
          }
          let data = clip.data
          let image = await Task.detached(priority: .utility) { () -> CGImage? in
            guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(
              src, 0,
              [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 56,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary)
          }.value
          if !Task.isCancelled, let image {
            Self.cache.setObject(
              image, forKey: clip.id as NSUUID, cost: image.bytesPerRow * image.height)
            thumbnail = image
          }
        }
      } else if let n = clip.colorValue {
        Circle().fill(
          Color(
            red: Double(n >> 16) / 255, green: Double((n >> 8) & 255) / 255,
            blue: Double(n & 255) / 255)
        ).overlay { Circle().stroke(.white.opacity(0.25)) }
      } else {
        Image(systemName: clip.symbol).foregroundStyle(.secondary)
      }
    }.frame(width: 20, height: 20)
  }
}
