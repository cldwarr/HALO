import CoreAudio
import SwiftUI

struct OutputRoute: Identifiable, Sendable {
  let id: AudioDeviceID
  let name: String
}

actor AudioRoutes {
  private let system = AudioObjectID(kAudioObjectSystemObject)

  func available() -> [OutputRoute] {
    var devices = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    var bytes: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &devices, 0, nil, &bytes) == noErr, bytes > 0
    else { return [] }
    var ids = [AudioDeviceID](repeating: 0, count: Int(bytes) / MemoryLayout<AudioDeviceID>.stride)
    let status = ids.withUnsafeMutableBytes { raw in
      AudioObjectGetPropertyData(system, &devices, 0, nil, &bytes, raw.baseAddress!)
    }
    guard status == noErr else { return [] }
    return ids.compactMap { id in
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDeviceCanBeDefaultDevice,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
      var eligible: UInt32 = 0
      var size = UInt32(MemoryLayout.size(ofValue: eligible))
      guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &eligible) == noErr,
        eligible != 0
      else { return nil }
      var name: Unmanaged<CFString>?
      address.mScope = kAudioObjectPropertyScopeGlobal
      address.mSelector = kAudioObjectPropertyName
      size = UInt32(MemoryLayout.size(ofValue: name))
      guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let name else {
        return nil
      }
      return OutputRoute(id: id, name: name.takeRetainedValue() as String)
    }
  }

  func select(_ device: AudioDeviceID) -> Bool {
    var value = device
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    return AudioObjectSetPropertyData(
      system, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: value)), &value) == noErr
  }
}

struct AudioOutput: View {
  let hardware: Hardware
  var compact = false
  @State private var reader = AudioRoutes()
  @State private var routes: [OutputRoute] = []
  @State private var failed = false
  var body: some View {
    VStack(alignment: compact ? .leading : .center, spacing: compact ? 4 : 12) {
      if !compact {
        Image(
          systemName: hardware.output.contains("AirPods") ? "airpodspro" : "speaker.wave.2"
        )
        .font(.title).foregroundStyle(PanelInk.label)
      }
      Text(hardware.output).font(.body.weight(.medium)).lineLimit(compact ? 2 : 1)
      if let charge = hardware.charge {
        HStack(spacing: 10) {
          if let l = charge.left { Label("\(l)%", systemImage: "airpod.left").help("Left") }
          if let r = charge.right { Label("\(r)%", systemImage: "airpod.right").help("Right") }
          if let c = charge.caseLevel {
            Label("\(c)%", systemImage: "airpods.chargingcase").help("Charging case")
          }
          if let device = charge.device, charge.left == nil && charge.right == nil {
            Label("\(device)%", systemImage: "battery.75percent")
          }
        }.font(.caption).foregroundStyle(.green).monospacedDigit()
      }
      if routes.count > 1 {
        Menu("Output device") {
          ForEach(routes) { route in
            Button {
              Task {
                failed = !(await reader.select(route.id))
                hardware.readAudio()
              }
            } label: {
              if hardware.outputID == route.id {
                Label(route.name, systemImage: "checkmark")
              } else {
                Text(route.name)
              }
            }
          }
        }.fixedSize()
      } else if !compact {
        Text("Audio output").foregroundStyle(.secondary)
      }
      if failed { Text("Could not switch output").foregroundStyle(.orange) }
    }.task(id: hardware.outputID) {
      if !compact { hardware.refreshCharge() }
      routes = await reader.available()
    }
  }
}
