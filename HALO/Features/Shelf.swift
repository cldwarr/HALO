import Quartz
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct ShelfItem: Identifiable {
  let id = UUID()
  let url: URL
  var pinned: Bool
  let icon: NSImage
  init(_ url: URL, pinned: Bool = false) {
    self.url = url
    self.pinned = pinned
    icon = NSWorkspace.shared.icon(forFile: url.path)
  }
}
@Observable @MainActor final class Shelf: NSObject, QLPreviewPanelDataSource {
  var items: [ShelfItem] = []
  var working = false
  var failed = false
  var sortedByType = false
  var visible: [ShelfItem] {
    sortedByType
      ? items.sorted { $0.url.pathExtension.lowercased() < $1.url.pathExtension.lowercased() }
      : items
  }
  func process(_ item: URL? = nil, format: OutputFormat? = nil) {
    guard !working else { return }
    let urls = items.map(\.url)
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.prompt = localized("Save copy here")
    panel.begin { [weak self] result in
      guard result == .OK, let folder = panel.url, let self else { return }
      working = true
      failed = false
      Task {
        defer { working = false }
        do {
          let output: URL
          if let item, let format {
            output = try await FileTools.shared.convert(item, as: format, folder: folder)
          } else {
            output = try await FileTools.shared.archive(urls, folder: folder)
          }
          add([output])
          NSWorkspace.shared.activateFileViewerSelecting([output])
        } catch { failed = true }
      }
    }
  }
  var preview: URL?
  func restore() {
    guard items.isEmpty,
      let records = UserDefaults.standard.array(forKey: "files") as? [[String: Data]]
    else { return }
    for r in records {
      var stale = false
      let resolved = r["bookmark"].flatMap {
        try? URL(
          resolvingBookmarkData: $0, options: [.withoutUI, .withoutMounting],
          bookmarkDataIsStale: &stale)
      }
      if let url = resolved ?? r["path"].flatMap({ URL(dataRepresentation: $0, relativeTo: nil) }) {
        items.append(ShelfItem(url, pinned: true))
      }
    }
  }
  func add(_ urls: [URL]) {
    for u in urls where u.isFileURL && !items.contains(where: { $0.url == u }) {
      items.append(ShelfItem(u))
    }
  }
  func save() {
    let records = items.filter(\.pinned).map { i in
      var data = ["path": i.url.dataRepresentation]
      data["bookmark"] = try? i.url.bookmarkData()
      return data
    }
    UserDefaults.standard.set(records, forKey: "files")
  }
  func show(_ url: URL) {
    preview = url
    guard let panel = QLPreviewPanel.shared() else { return }
    panel.dataSource = self
    panel.reloadData()
    panel.makeKeyAndOrderFront(nil)
  }
  nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { 1 }
  nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (
    any QLPreviewItem
  )! {
    MainActor.assumeIsolated { preview as NSURL? }
  }
}
struct ShelfView: View {
  let shelf: Shelf
  let dragging: Bool
  var body: some View {
    VStack(spacing: 4) {
      if !shelf.items.isEmpty {
        HStack {
          Toggle(
            "Sort by type",
            isOn: Binding(get: { shelf.sortedByType }, set: { shelf.sortedByType = $0 })
          ).toggleStyle(.button)
          Button("Create ZIP") { shelf.process() }.disabled(shelf.working)
          if shelf.working { ProgressView().controlSize(.small) }
          if shelf.failed { Text("Could not save copy").foregroundStyle(.orange) }
          Spacer()
          Text("Right-click for conversion").font(.caption).foregroundStyle(.secondary)
        }.controlSize(.small)
      }
      ScrollView(.horizontal) {
        LazyHStack(spacing: 12) {
          ForEach(shelf.visible) { item in
            VStack(spacing: 8) {
              Button {
                shelf.show(item.url)
              } label: {
                Thumbnail(item: item)
              }.buttonStyle(.plain).accessibilityLabel("Quick Look")
              Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
              HStack {
                Button {
                  if let i = shelf.items.firstIndex(where: { $0.id == item.id }) {
                    shelf.items[i].pinned.toggle()
                    shelf.save()
                  }
                } label: {
                  Image(systemName: item.pinned ? "pin.fill" : "pin")
                }.accessibilityLabel("Pin")
                ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up") }
                Button {
                  shelf.items.removeAll { $0.id == item.id }
                  shelf.save()
                } label: {
                  Image(systemName: "xmark")
                }.accessibilityLabel("Remove")
              }.buttonStyle(.borderless)
            }.frame(width: 100, height: 132).background(
              .white.opacity(0.08), in: .rect(cornerRadius: 16)
            )
            .onDrag { NSItemProvider(object: item.url as NSURL) }
            .contextMenu {
              if UTType(filenameExtension: item.url.pathExtension)?.conforms(to: .image) == true {
                Menu("Save image as") {
                  ForEach(OutputFormat.allCases, id: \.self) { format in
                    Button(LocalizedStringKey(format.rawValue)) {
                      shelf.process(item.url, format: format)
                    }
                  }
                }.disabled(shelf.working)
              }
              Button("AirDrop") {
                NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [item.url])
              }.disabled(NSSharingService(named: .sendViaAirDrop) == nil)
              Button("Copy path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
              }
              Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
              }
            }
          }
        }
      }.overlay {
        if shelf.items.isEmpty || dragging {
          Label("Drop files here", systemImage: "tray.and.arrow.down").foregroundStyle(
            dragging ? .blue : .secondary
          )
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.85))
        }
      }.overlay {
        if dragging {
          RoundedRectangle(cornerRadius: 16).stroke(
            .blue, style: .init(lineWidth: 2, dash: [6, 5]))
        }
      }
    }
  }

}
struct Thumbnail: View {
  let item: ShelfItem
  var side: CGFloat = 52
  @State private var image: NSImage?
  @State private var missing = false
  @Environment(\.displayScale) var scale
  var body: some View {
    Image(nsImage: image ?? item.icon).resizable().scaledToFit().frame(width: side, height: side)
      .overlay(alignment: .bottomTrailing) {
        if missing { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
      }
      .task(id: item.id) {
        let url = item.url
        missing = !(await Task.detached { FileManager.default.fileExists(atPath: url.path) }.value)
        guard !missing, !Task.isCancelled else { return }
        let request = QLThumbnailGenerator.Request(
          fileAt: url, size: CGSize(width: side, height: side), scale: scale,
          representationTypes: .thumbnail)
        if let result = try? await QLThumbnailGenerator.shared.generateBestRepresentation(
          for: request), !Task.isCancelled
        {
          image = result.nsImage
        }
      }
  }
}
