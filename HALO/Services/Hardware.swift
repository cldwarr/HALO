import AudioToolbox
import CoreAudio
import IOKit.ps
import SwiftUI

struct Battery: Equatable {
  let percent: Int, plugged: Bool, charging: Bool, minutes: Int, health: String?
  static func read() -> Battery? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    else { return nil }
    for item in list {
      guard
        let d = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
        d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
        let capacity = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int,
        max > 0
      else { continue }
      let charging = d[kIOPSIsChargingKey] as? Bool == true
      return Battery(
        percent: capacity * 100 / max,
        plugged: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
        charging: charging,
        minutes: d[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1,
        health: d["BatteryHealth"] as? String)
    }
    return nil
  }
}
@Observable @MainActor final class Hardware {
  var battery: Battery?
  var output = ""
  var charge: AccessoryCharge?
  private let reader = AccessoryReader()
  private var readTask: Task<Void, Never>?
  var airPods: Bool { output.localizedCaseInsensitiveContains("AirPods") }
  func refreshCharge() {
    readTask?.cancel()
    guard airPods else {
      charge = nil
      return
    }
    let name = output
    readTask = Task { [weak self, reader] in
      let level = await reader.read(name: name)
      guard !Task.isCancelled, self?.output == name else { return }
      self?.charge = level
    }
  }
  var onVolume: ((Double) -> Void)?
  private var volumeListener: AudioObjectPropertyListenerBlock?
  private var volumeKey = AudioObjectPropertyAddress(
    mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
    mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
  var outputID: AudioDeviceID = 0 {
    didSet {
      guard oldValue != outputID else { return }
      if let volumeListener {
        AudioObjectRemovePropertyListenerBlock(oldValue, &volumeKey, .main, volumeListener)
        self.volumeListener = nil
      }
      guard outputID != 0 else { return }
      let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.readVolume() }
      }
      if AudioObjectAddPropertyListenerBlock(outputID, &volumeKey, .main, block) == noErr {
        volumeListener = block
      }
    }
  }
  private func readVolume() {
    var value: Float32 = 0
    var count = UInt32(MemoryLayout<Float32>.size)
    if outputID != 0,
      AudioObjectGetPropertyData(outputID, &volumeKey, 0, nil, &count, &value) == noErr,
      value.isFinite
    {
      onVolume?(min(1, max(0, Double(value))))
    }
  }
  var notify: ((Widget, String, Int) -> Void)?
  private var powerSource: CFRunLoopSource?
  private var listener: AudioObjectPropertyListenerBlock?
  private var address = AudioObjectPropertyAddress(
    mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain)
  func configure(_ enabled: [Widget]) {
    if enabled.contains(.power) && powerSource == nil {
      powerSource = IOPSNotificationCreateRunLoopSource(
        { context in
          guard let context else { return }
          MainActor.assumeIsolated {
            Unmanaged<Hardware>.fromOpaque(context).takeUnretainedValue().readPower()
          }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
      if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }
      readPower()
    } else if !enabled.contains(.power), let source = powerSource {
      CFRunLoopSourceInvalidate(source)
      powerSource = nil
      battery = nil
    }
    let system = AudioObjectID(kAudioObjectSystemObject)
    if enabled.contains(.audio) && listener == nil {
      let handler: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.readAudio() }
      }
      if AudioObjectAddPropertyListenerBlock(system, &address, .main, handler) == noErr {
        listener = handler
      }
      readAudio()
    } else if !enabled.contains(.audio), let handler = listener {
      AudioObjectRemovePropertyListenerBlock(system, &address, .main, handler)
      outputID = 0
      listener = nil
      output = ""
      charge = nil
      readTask?.cancel()
    }
  }
  func readPower() {
    let old = battery
    battery = Battery.read()
    EnergyPolicy.onBattery = battery?.plugged == false
    guard let old, let b = battery else { return }
    let low = old.percent > 20 && b.percent <= 20 && !b.plugged
    if b.plugged != old.plugged || b.charging != old.charging || low
      || (b.percent == 100 && old.percent < 100)
    {
      let label =
        low
        ? "Low battery"
        : b.charging
          ? "Charging"
          : b.percent == 100 ? "Fully charged" : b.plugged ? "Power adapter" : "On battery"
      notify?(.power, localized(label) + " · \(b.percent)%", low ? 4 : 2)
    }
  }
  func readAudio() {
    var device: AudioDeviceID = 0
    var size = UInt32(MemoryLayout.size(ofValue: device))
    guard
      AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
    else { return }
    var name: Unmanaged<CFString>?
    var key = AudioObjectPropertyAddress(
      mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    size = UInt32(MemoryLayout.size(ofValue: name))
    guard AudioObjectGetPropertyData(device, &key, 0, nil, &size, &name) == noErr,
      let value = name?.takeRetainedValue() as String?
    else { return }
    let previous = output
    outputID = device
    output = value
    if previous != value {
      charge = nil
      refreshCharge()
      if !previous.isEmpty { notify?(.audio, value, 1) }
    }
  }
}
func localized(_ key: String) -> String {
  let language = UserDefaults.standard.string(forKey: "language") ?? ""
  let bundle =
    Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
  return bundle.localizedString(forKey: key, value: key, table: nil)
}
struct HardwareView: View {
  let hardware: Hardware
  let widget: Widget
  var body: some View {
    VStack(spacing: 12) {
      if widget == .power, let b = hardware.battery {
        HStack {
          Image(systemName: b.charging ? "battery.100percent.bolt" : "battery.75percent")
            .foregroundStyle(.green)
          Text("\(b.percent)%").monospacedDigit().contentTransition(.numericText())
        }.font(.largeTitle).animation(.easeOut(duration: 0.16), value: b.percent)
        ProgressView(value: Double(b.percent), total: 100).tint(.green).frame(width: 200)
        Text(b.charging ? "Charging" : b.plugged ? "Power adapter" : "On battery")
        if b.minutes > 0 {
          Text(clock(Double(b.minutes) * 60 / 60) + " h").foregroundStyle(.secondary)
        }
        if let health = b.health { Text(health) }
      } else if widget == .audio && !hardware.output.isEmpty {
        AudioOutput(hardware: hardware)
      } else {
        Text("No data available")
      }
    }
  }
}

// Query only on an output change or a user opening the device details.
private actor AccessoryReader {
  func read(name: String) -> AccessoryCharge? {
    guard !Task.isCancelled else { return nil }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
    process.arguments = ["SPBluetoothDataType", "-json", "-timeout", "4"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { return nil }
    return AccessoryCharge.read(bytes, name: name)
  }
}
