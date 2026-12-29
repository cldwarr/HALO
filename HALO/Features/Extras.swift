import AVFoundation
import CoreImage.CIFilterBuiltins
import CoreWLAN
import SwiftUI
import Translation
import UniformTypeIdentifiers

struct ExtraCard: View {
  let model: Model
  let widget: Widget
  let expanded: Bool
  var body: some View {
    Group {
      switch widget {
      case .awake:
        Button {
          model.utility.toggleAwake()
        } label: {
          Label(
            model.utility.awake ? "Allow sleep" : "Keep display awake",
            systemImage: model.utility.awake ? "sun.max.fill" : "cup.and.saucer")
        }
      case .focus: FocusCard(timers: model.timers)
      case .qr: QRCard(expanded: expanded)
      case .translate: TranslationCard(expanded: expanded)
      case .recorder: RecordCard(service: model.utility, expanded: expanded)
      case .disk, .bluetooth, .wifi, .speedTest: SystemExtra(widget: widget, expanded: expanded)
      case .screenshots: ShotsCard(shelf: model.shelf, expanded: expanded)
      case .developer: DeveloperCard(model: model, expanded: expanded)
      case .github, .currency: RemoteCard(widget: widget, expanded: expanded)
      case .downloads: TransferCard(model: model, expanded: expanded)
      default: EmptyView()
      }
    }.frame(maxWidth: .infinity, alignment: .leading).controlSize(.small).buttonStyle(.bordered)
  }
}

@Observable @MainActor final class UtilitySession {
  private var assertion: NSObjectProtocol?
  private var recorder: AVAudioRecorder?
  private var pending: Task<Void, Never>?
  var awake: Bool { assertion != nil }
  var recording: Bool { recorder?.isRecording == true }
  var changed: (() -> Void)?
  var started: Date? { didSet { changed?() } }
  var result: URL?
  var failed = false
  func toggleAwake() {
    if let assertion {
      ProcessInfo.processInfo.endActivity(assertion)
      self.assertion = nil
    } else {
      assertion = ProcessInfo.processInfo.beginActivity(
        options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled], reason: "HALO Stay Awake")
    }
  }
  func stop() {
    pending?.cancel()
    recorder?.stop()
    result = recorder?.url ?? result
    recorder = nil
    started = nil
  }
  func record() {
    pending?.cancel()
    pending = Task {
      failed = false
      let allowed = await AVCaptureDevice.requestAccess(for: .audio)
      guard !Task.isCancelled else { return }
      guard allowed else {
        failed = true
        return
      }
      do {
        let folder = URL.musicDirectory.appending(path: "HALO")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "HALO-" + UUID().uuidString + ".m4a")
        let next = try AVAudioRecorder(
          url: url,
          settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 96000,
          ])
        guard next.record() else {
          failed = true
          return
        }
        recorder = next
        started = .now
      } catch { failed = true }
    }
  }
}
private struct RecordCard: View {
  let service: UtilitySession
  let expanded: Bool
  var body: some View {
    VStack(alignment: .leading) {
      HStack {
        Button {
          if service.recording { service.stop() } else { service.record() }
        } label: {
          Label(
            service.recording ? "Stop recording" : "Record audio",
            systemImage: service.recording ? "stop.circle.fill" : "mic.fill")
        }.tint(service.recording ? .red : .accentColor)
        if let start = service.started { Text(start, style: .timer).monospacedDigit() }
      }
      if service.failed { Text("Check microphone access").foregroundStyle(.orange) }
      if let url = service.result {
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
      } else if expanded {
        Text("~/Music/HALO").font(.caption).foregroundStyle(.secondary)
      }
    }
  }
}

private struct FocusCard: View {
  let timers: Timers
  @AppStorage("focusCount") var count = 0
  @AppStorage("focusDay") var day = 0.0
  @AppStorage("focusToday") var today = 0
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("Today")
        Text(String(Calendar.current.isDateInToday(Date(timeIntervalSince1970: day)) ? today : 0))
          .bold()
        Text("All sessions")
        Text(String(count)).bold()
      }.lineLimit(1).minimumScaleFactor(0.75)
      if let live = timers.items.first(where: { $0.pomodoro }) {
        if let end = live.deadline { Text(end, style: .timer) } else { Text(clock(live.paused)) }
      } else {
        Button("Start 25 min") { timers.start(25, focus: true) }
      }
    }
  }
}
private struct QRCard: View {
  let expanded: Bool
  @State private var input = ""
  @State private var image: CGImage?
  var body: some View {
    if expanded {
      HStack {
        VStack {
          TextField("Text or URL", text: $input).onTapGesture {}
          Button("Create QR code") {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(input.utf8)
            filter.correctionLevel = "M"
            if let output = filter.outputImage {
              image = CIContext().createCGImage(output, from: output.extent)
            }
          }.disabled(input.isEmpty || input.utf8.count > 1000)
          if let image {
            Button("Copy") {
              let b = NSPasteboard.general
              b.clearContents()
              b.writeObjects([NSImage(cgImage: image, size: NSSize(width: 512, height: 512))])
            }
          }
        }
        if let image {
          Image(decorative: image, scale: 1).resizable().interpolation(.none).scaledToFit().padding(
            10
          ).background(.white).frame(width: 164, height: 164)
        }
      }.onChange(of: input) { image = nil }
    } else {
      Text("Create QR code").foregroundStyle(.secondary)
    }
  }
}
private struct TranslationCard: View {
  let expanded: Bool
  @State private var text = ""
  @State private var output = ""
  @State private var config: TranslationSession.Configuration?
  @State private var toRussian = true
  var body: some View {
    if expanded {
      VStack {
        HStack {
          TextField("Text to translate", text: $text).onTapGesture {}
          Button("Paste") { text = NSPasteboard.general.string(forType: .string) ?? "" }
          Button(toRussian ? "EN → RU" : "RU → EN") {
            toRussian.toggle()
            config = nil
            output = ""
          }
          Button("Translate") {
            if config != nil {
              config?.invalidate()
            } else {
              config = .init(
                source: Locale.Language(identifier: toRussian ? "en" : "ru"),
                target: Locale.Language(identifier: toRussian ? "ru" : "en"))
            }
          }.disabled(text.isEmpty)
        }
        ScrollView {
          Text(output).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
      }.translationTask(config) { @Sendable [text] session in
        do {
          let result = try await session.translate(text)
          if !Task.isCancelled {
            let translated = result.targetText
            await MainActor.run { output = translated }
          }
        } catch {
          if !Task.isCancelled {
            await MainActor.run { output = localized("Check installed languages") }
          }
        }
      }
    } else {
      Text("English ↔ Russian").foregroundStyle(.secondary)
    }
  }
}

actor MachineReader {
  static func run(_ path: String, _ args: [String]) throws -> Data {
    let tool = Process()
    let pipe = Pipe()
    tool.executableURL = URL(filePath: path)
    tool.arguments = args
    tool.standardOutput = pipe
    tool.standardError = FileHandle.nullDevice
    try tool.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    tool.waitUntilExit()
    guard tool.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
    return data
  }
  func read(_ widget: Widget) throws -> [String] {
    switch widget {
    case .disk:
      let info = try URL(filePath: "/System/Volumes/Data").resourceValues(forKeys: [
        .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
      ])
      guard let bytes = info.volumeAvailableCapacity, let total = info.volumeTotalCapacity else {
        return []
      }
      return [
        localized("Available") + "  "
          + ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file),
        localized("Total") + "  "
          + ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file),
      ]
    case .wifi:
      guard let device = CWWiFiClient.shared().interface(), device.powerOn(),
        device.transmitRate() > 0
      else { return [] }
      return [
        String(format: "%.0f Mbps", device.transmitRate()),
        "RSSI  \(device.rssiValue()) dBm  ·  SNR \(device.rssiValue()-device.noiseMeasurement()) dB",
      ]
    case .bluetooth:
      let data = try Self.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"])
      guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
        let sections = root["SPBluetoothDataType"] as? [[String: Any]]
      else { return [] }
      return sections.flatMap { $0["device_connected"] as? [[String: Any]] ?? [] }.flatMap {
        $0.keys
      }.map { name in
        let level = AccessoryCharge.read(data, name: name)?.listening
        return name + (level.map { "  ·  \($0)%" } ?? "")
      }
    case .speedTest:
      let data = try Self.run("/usr/bin/networkQuality", ["-c", "-M", "15"])
      guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
        let down = object["dl_throughput"] as? Double, let up = object["ul_throughput"] as? Double
      else { return [] }
      return [String(format: "↓ %.1f Mbps", down / 1e6), String(format: "↑ %.1f Mbps", up / 1e6)]
    default: return []
    }
  }
}
private struct SystemExtra: View {
  let widget: Widget
  let expanded: Bool
  @State private var rows: [String] = []
  @State private var request = 0
  @State private var loading = false
  @State private var failed = false
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if loading {
        ProgressView().controlSize(.small)
      } else if failed {
        Text("No data available").foregroundStyle(.secondary)
      } else if !rows.isEmpty {
        ScrollView {
          VStack(alignment: .leading, spacing: 6) {
            ForEach(rows.indices, id: \.self) { i in Text(rows[i]).monospacedDigit().lineLimit(1) }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      if widget == .speedTest || widget == .bluetooth || expanded {
        if expanded && widget == .speedTest {
          Text("Uses internet traffic via Apple networkQuality").font(.caption)
        }
        Button(widget == .speedTest ? "Run internet test" : "Refresh") { request += 1 }.disabled(
          loading)
      }
    }.task(id: request) {
      guard request > 0 || (widget != .speedTest && widget != .bluetooth) else { return }
      loading = true
      let values = try? await MachineReader().read(widget)
      guard !Task.isCancelled else { return }
      rows = values ?? []
      failed = rows.isEmpty
      loading = false
    }
  }
}
