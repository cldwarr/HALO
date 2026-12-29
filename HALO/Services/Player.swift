import Accelerate
import AppKit
import ImageIO

protocol PlayerAdapter: Sendable {
  var id: String { get }
  var divisor: Double { get }
  var artwork: String { get }
}
struct ApplePlayer: PlayerAdapter {
  let id = "com.apple.Music"
  let divisor = 1.0
  let artwork = "raw data of artwork 1 of current track"
}
struct SpotifyPlayer: PlayerAdapter {
  let id = "com.spotify.client"
  let divisor = 1000.0
  let artwork = "artwork url of current track"
}
enum Player: String, CaseIterable {
  case apple = "Apple Music"
  case spotify = "Spotify"
  case yandex = "Яндекс Музыка"
  var adapter: any PlayerAdapter {
    switch self {
    case .apple: ApplePlayer()
    case .spotify: SpotifyPlayer()
    case .yandex: YandexPlayer()
    }
  }
}
struct Track: Sendable {
  let title: String, artist: String, playing: Bool, duration: Double, position: Double,
    volume: Double
  let date = Date()
  func elapsed(_ now: Date) -> Double {
    max(0, min(duration, position + (playing ? now.timeIntervalSince(date) : 0)))
  }
}
struct Cover: Sendable {
  let image: CGImage
  let rgb: [UInt8]
  let backdrop: CGImage?
  init(image: CGImage, rgb: [UInt8]) {
    self.image = image
    self.rgb = rgb
    // Low-pass the art once per cover instead of blurring a full-size view on every frame.
    backdrop = Self.blur(image)
  }
  private static func blur(_ image: CGImage) -> CGImage? {
    func buffer() -> CGContext? {
      CGContext(
        data: nil, width: 96, height: 48, bitsPerComponent: 8, bytesPerRow: 384,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    guard let a = buffer(), let b = buffer() else { return nil }
    a.interpolationQuality = .high
    a.draw(image, in: CGRect(x: 0, y: 0, width: 96, height: 48))
    var source = vImage_Buffer(data: a.data, height: 48, width: 96, rowBytes: 384)
    var destination = vImage_Buffer(data: b.data, height: 48, width: 96, rowBytes: 384)
    return withExtendedLifetime((a, b)) {
      for _ in 0..<3 {
        guard
          vImageBoxConvolve_ARGB8888(
            &source, &destination, nil, 0, 0, 17, 25, nil,
            vImage_Flags(kvImageEdgeExtend)) == kvImageNoError
        else { return nil }
        swap(&source, &destination)
      }
      return b.makeImage()
    }
  }
}
actor PlayerBridge {
  private var order: [String] = []
  private var cache: [String: Cover] = [:]
  private func run(_ adapter: any PlayerAdapter, _ body: String, raw: Bool = false) -> String? {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    let script = """
      with timeout of 3 seconds
      tell application id "\(adapter.id)"
      \(body)
      end tell
      end timeout
      """
    process.arguments = ["-s", raw ? "s" : "h", "-e", script]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { return nil }
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
  }
  func read(_ player: Player, command: String) -> Track? {
    let adapter = player.adapter
    guard
      let output = run(
        adapter,
        """
        \(command)
        set t to current track
        set sep to ASCII character 31
        return (name of t) & sep & (artist of t) & sep & (player state as text) & sep & (duration of t as text) & sep & (player position as text) & sep & (sound volume as text)
        """)
    else { return nil }
    let a = output.components(separatedBy: "\u{1f}")
    guard a.count == 6 else { return nil }
    func number(_ i: Int) -> Double { Double(a[i].replacingOccurrences(of: ",", with: ".")) ?? 0 }
    return Track(
      title: a[0], artist: a[1], playing: a[2] == "playing", duration: number(3) / adapter.divisor,
      position: number(4), volume: number(5))
  }
  func cover(_ player: Player, track: Track, remote: Bool) async -> Cover? {
    if player == .spotify && !remote { return nil }
    let key = player.rawValue + track.artist + "\u{1f}" + track.title
    if let hit = cache[key] {
      order.removeAll { $0 == key }
      order.append(key)
      return hit
    }
    let a = player.adapter
    guard let source = run(a, "return " + a.artwork, raw: player == .apple) else { return nil }
    var data = Data()
    if player == .apple {
      guard source.hasPrefix("«data "), source.hasSuffix("»"), source.utf8.count < 24_000_000 else {
        return nil
      }
      var high: UInt8?
      for c in source.dropFirst(10).dropLast().utf8 {
        let v: UInt8
        switch c {
        case 48...57: v = c - 48
        case 65...70: v = c - 55
        case 97...102: v = c - 87
        default: return nil
        }
        if let h = high {
          data.append(h * 16 + v)
          high = nil
        } else {
          high = v
        }
      }
    } else {
      guard let url = URL(string: source), url.scheme == "https", url.host == "i.scdn.co",
        let bytes = try? await URLSession(configuration: .ephemeral).data(from: url).0,
        bytes.count < 12_000_000
      else { return nil }
      data = bytes
    }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 264,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary),
      let ctx = CGContext(
        data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    guard let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    let cover = Cover(image: image, rgb: [bytes[0], bytes[1], bytes[2]])
    if order.count >= 6 { cache.removeValue(forKey: order.removeFirst()) }
    order.append(key)
    cache[key] = cover
    return cover
  }
}
@Observable @MainActor final class Playback: NSObject {
  var track: Track?
  var cover: Cover?
  var unavailable = false
  var player: Player?
  var changed: (() -> Void)?
  private let yandex = YandexBridge()
  private var volumeWork: Task<Void, Never>?
  var pendingVolume: Double?
  private var bridge = PlayerBridge()
  func adjustVolume(_ change: Double) {
    guard let track, track.volume >= 0, player != nil else { return }
    let level = min(100, max(0, (pendingVolume ?? track.volume) + change))
    pendingVolume = level
    volumeWork?.cancel()
    volumeWork = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(95)) } catch { return }
      self?.send("set sound volume to \(Int(level.rounded()))")
      do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
      self?.pendingVolume = nil
    }
  }
  func openYandex() {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: YandexPlayer().id)
    else { return }
    NSWorkspace.shared.open(url)
  }
  private var task: Task<Void, Never>?
  func select(_ value: Player?) {
    DistributedNotificationCenter.default().removeObserver(self)
    NSWorkspace.shared.notificationCenter.removeObserver(self)
    task?.cancel()
    volumeWork?.cancel()
    pendingVolume = nil
    track = nil
    cover = nil
    player = value
    unavailable = false
    changed?()
    guard let value else {
      bridge = PlayerBridge()
      return
    }
    let name =
      value == .apple ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged"
    if value != .yandex {
      DistributedNotificationCenter.default().addObserver(
        self, selector: #selector(refresh), name: .init(name), object: nil)
    }
    for event in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didWakeNotification, NSWorkspace.didActivateApplicationNotification,
    ] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(workspaceEvent(_:)), name: event, object: nil)
    }
    refresh()
  }
  @objc func workspaceEvent(_ notification: Notification) {
    if notification.name == NSWorkspace.didWakeNotification
      || (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
        .bundleIdentifier == player?.adapter.id
    {
      refresh()
    }
  }
  @objc func refresh() { send("") }
  func send(_ command: String) {
    guard let player else { return }
    task?.cancel()
    guard
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: player.adapter.id)
        .first
    else {
      track = nil
      cover = nil
      unavailable = true
      changed?()
      return
    }
    task = Task {
      if command.isEmpty { try? await Task.sleep(for: .milliseconds(160)) }
      guard !Task.isCancelled else { return }
      if player == .yandex {
        let pid = app.processIdentifier
        let next = await yandex.read(pid: pid, command: command)
        guard !Task.isCancelled else { return }
        track = next
        unavailable = next == nil
        changed?()
        if !command.isEmpty {
          do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
          refresh()
        }
        return
      }
      let next = await bridge.read(player, command: command)
      guard !Task.isCancelled else { return }
      if next == nil { cover = nil }
      track = next
      unavailable = next == nil
      changed?()
      if let next {
        let image = await bridge.cover(
          player, track: next, remote: UserDefaults.standard.bool(forKey: "remote"))
        if !Task.isCancelled { cover = image }
      }
    }
  }
}
