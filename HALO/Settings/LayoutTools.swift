import Darwin
import SwiftUI
import UniformTypeIdentifiers

struct LayoutTools: View {
  let model: Model
  @State private var error = ""
  var body: some View {
    Section("Live layout") {
      NotchPreview(model: model, expanded: true, corner: model.corner, scale: model.scale)
        .frame(maxWidth: .infinity).modifier(PreviewSurface(eco: false))
      HStack {
        Button("Edit in notch") {
          model.open()
          model.editingCards = true
        }
        Spacer()
        Button("Import layout") {
          let panel = NSOpenPanel()
          panel.allowedContentTypes = [.json]
          panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
              let file = try FileHandle(forReadingFrom: url)
              defer { try? file.close() }
              try model.widgets.importPage(file.read(upToCount: 32769) ?? Data())
              error = ""
            } catch { self.error = error.localizedDescription }
          }
        }
        Button("Export layout") {
          let panel = NSSavePanel()
          panel.allowedContentTypes = [.json]
          panel.nameFieldStringValue = "HALO.json"
          panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
              try model.widgets.exportPage().write(to: url, options: .atomic)
              error = ""
            } catch { self.error = error.localizedDescription }
          }
        }
      }
      Text("Import creates a page. Disabled modules stay off.").font(.caption).foregroundStyle(
        .secondary)
      if !error.isEmpty { Text(error).foregroundStyle(.orange) }
    }
  }
}
struct MotionSettings: View {
  @AppStorage("motionProfile") var profile = "liquid"
  @AppStorage("panelOpacity") var opacity = 1.0
  var body: some View {
    Picker("Motion style", selection: $profile) {
      Text("Liquid").tag("liquid")
      Text("Soft").tag("soft")
      Text("Quick").tag("quick")
    }
    Slider(value: $opacity, in: 0.76...1, step: 0.02) { Text("Panel opacity") }
  }
}
@MainActor enum EnergyPolicy {
  static var onBattery = Battery.read()?.plugged == false
  static var conserving: Bool {
    ProcessInfo.processInfo.isLowPowerModeEnabled
      || (UserDefaults.standard.object(forKey: "adaptivePower") as? Bool ?? true) && onBattery
  }
  static func interval(_ normal: Double) -> Double {
    conserving ? max(normal, 5) : normal
  }
}
struct Diagnostics: View {
  let model: Model
  @AppStorage("adaptivePower") var adaptive = true
  @State private var usage = "—"
  @State private var memory = "—"
  var body: some View {
    Section("HALO diagnostics") {
      Toggle("Reduce sampling on battery", isOn: $adaptive)
      LabeledContent("CPU", value: usage)
      LabeledContent("Memory footprint", value: memory)
      LabeledContent("Enabled modules", value: String(model.widgets.active.count))
    }.monospacedDigit().task {
      var t = ProcessInfo.processInfo.systemUptime
      var c = clock()
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        let now = ProcessInfo.processInfo.systemUptime
        let ticks = clock()
        usage = String(
          format: "%.2f %%", Double(ticks - c) * 100 / Double(CLOCKS_PER_SEC) / max(0.01, now - t))
        c = ticks
        t = now
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
        let status = withUnsafeMutablePointer(to: &info) { ptr in
          ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
          }
        }
        if status == KERN_SUCCESS {
          memory = ByteCountFormatter.string(
            fromByteCount: Int64(info.phys_footprint), countStyle: .memory)
        }
      }
    }
  }
}
