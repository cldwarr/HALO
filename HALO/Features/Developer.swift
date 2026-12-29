import SwiftUI

actor GitReader {
  func summary(_ path: String) throws -> [String] {
    let data = try MachineReader.run(
      "/usr/bin/git",
      [
        "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", path, "status", "--branch",
        "--porcelain=v1", "--ignore-submodules=all",
      ])
    let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
    guard let first = lines.first else { return [] }
    return [
      String(first.dropFirst(3)), localized("Changed paths") + " · " + String(lines.count - 1),
    ]
  }
}
struct DeveloperCard: View {
  let model: Model
  let expanded: Bool
  @AppStorage("developerFolder") var folder = ""
  @State private var rows: [String] = []
  @State private var count = 0
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Button("Choose project") {
          let panel = NSOpenPanel()
          panel.canChooseDirectories = true
          panel.canChooseFiles = false
          panel.begin { if $0 == .OK, let url = panel.url { folder = url.path } }
        }
        if !folder.isEmpty {
          Button {
            count += 1
          } label: {
            Image(systemName: "arrow.clockwise")
          }.help("Refresh")
          if expanded {
            Button("Open editor") {
              let target = URL(filePath: folder)
              if let editor = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: "com.microsoft.VSCode")
              {
                NSWorkspace.shared.open(
                  [target], withApplicationAt: editor,
                  configuration: NSWorkspace.OpenConfiguration())
              } else {
                let files =
                  (try? FileManager.default.contentsOfDirectory(
                    at: target, includingPropertiesForKeys: nil)) ?? []
                NSWorkspace.shared.open(
                  files.first {
                    ["xcodeproj", "xcworkspace"].contains($0.pathExtension)
                      || $0.lastPathComponent == "Package.swift"
                  } ?? target)
              }
            }
          }
        }
      }
      if let latest = model.feed.build {
        HStack {
          Text(latest.project)
          Text(LocalizedStringKey(latest.status.rawValue))
          if let seconds = latest.seconds { Text(clock(Double(seconds))) }
        }
        if expanded {
          Text(latest.task)
          if let percent = latest.percent { ProgressView(value: Double(percent), total: 100) }
        }
      }
      if !rows.isEmpty {
        Text(rows.joined(separator: "  ·  ")).font(.callout.monospaced()).lineLimit(
          expanded ? 2 : 1)
      }
    }.task(id: folder + String(count)) {
      guard !folder.isEmpty else { return }
      let result = try? await GitReader().summary(folder)
      if !Task.isCancelled { rows = result ?? [localized("No Git repository")] }
    }
  }
}
