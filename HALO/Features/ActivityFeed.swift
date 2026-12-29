import SwiftUI

@Observable @MainActor final class ActivityFeed {
  var latest: Activity?
  var build: Activity?
  var capture: Activity?
  private var acceptAI = false
  private var acceptDev = false
  private var watcher: DispatchSourceFileSystemObject?
  func configure(ai: Bool, dev: Bool, notify: @escaping @MainActor (Widget, String) -> Void) {
    acceptAI = ai
    acceptDev = dev
    if !ai { latest = nil }
    if !dev {
      build = nil
      capture = nil
    }
    guard ai || dev else {
      watcher?.cancel()
      watcher = nil
      latest = nil
      return
    }
    guard watcher == nil else { return }
    let dir = URL.applicationSupportDirectory.appending(path: "HALO/Activity")
    try? FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let fd = open(dir.path, O_EVTONLY)
    guard fd >= 0 else { return }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd, eventMask: .write, queue: .main)
    source.setCancelHandler { close(fd) }
    source.setEventHandler { [weak self] in
      guard let self, watcher != nil else { return }
      let file = dir.appending(path: "event.json")
      let input = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
      guard input >= 0 else { return }
      let handle = FileHandle(fileDescriptor: input, closeOnDealloc: true)
      guard let data = try? handle.read(upToCount: 2049), let e = Activity.parse(data) else {
        return
      }
      let dev = [.tests, .xcode, .capture].contains(e.source)
      guard dev ? acceptDev : acceptAI else { return }
      if e.source == .capture { capture = e } else if dev { build = e } else { latest = e }
      notify(dev ? .developer : .ai, e.project + " · " + localized(e.status.rawValue))
    }
    watcher = source
    source.resume()
  }
}
struct ActivityView: View {
  let feed: ActivityFeed
  var body: some View {
    VStack(spacing: 8) {
      if let e = feed.latest {
        Text(e.source.rawValue.capitalized + " · " + e.project).foregroundStyle(.secondary)
        Text(e.task).font(.body.weight(.medium))
        Text(LocalizedStringKey(e.status.rawValue)).foregroundStyle(
          e.status == .failed ? Color.red : PanelInk.memory)
        if let seconds = e.seconds { Text(clock(Double(seconds))).monospacedDigit() }
      } else {
        Label("Waiting for local events", systemImage: "terminal").foregroundStyle(PanelInk.label)
      }
    }
  }
}
struct Actions: View {
  let compact: Bool
  var body: some View {
    HStack(spacing: compact ? 4 : 16) {
      ForEach(
        [
          "com.apple.finder", "com.apple.calculator", "com.apple.Terminal",
          "com.apple.systempreferences",
        ], id: \.self
      ) { id in
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
          ActionButton(url: url, compact: compact)
        }
      }
    }
  }
}

private struct ActionButton: View {
  let url: URL
  let compact: Bool
  @State private var icon: NSImage?
  var body: some View {
    let name = FileManager.default.displayName(atPath: url.path)
    Button {
      NSWorkspace.shared.open(url)
    } label: {
      VStack(spacing: compact ? 0 : 4) {
        if let icon {
          Image(nsImage: icon).resizable().frame(
            width: compact ? 32 : 52, height: compact ? 32 : 52)
        }
        Text(name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
          .frame(height: compact ? 0 : 28, alignment: .top).opacity(compact ? 0 : 1).clipped()
      }.frame(maxWidth: compact ? .infinity : 80).frame(height: compact ? 40 : 100)
        .contentShape(Rectangle())
    }.buttonStyle(.plain).help(name).accessibilityLabel(name)
      .onAppear { if icon == nil { icon = NSWorkspace.shared.icon(forFile: url.path) } }
  }
}
