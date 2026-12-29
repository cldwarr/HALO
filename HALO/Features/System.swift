import Darwin
import SwiftUI

struct Sample: Sendable {
  var cpu = 0.0, ram = 0.0, disk = 0.0, down = 0.0, up = 0.0
}
actor Sampler {
  var last: (busy: Double, idle: Double, rx: Double, tx: Double, date: Date)?
  func sample(includeStorage: Bool = true, networkOnly: Bool = false) -> Sample {
    var result = Sample()
    var busy = 0.0
    var idle = 0.0
    if !networkOnly {
      let host = mach_host_self()
      defer { mach_port_deallocate(mach_task_self_, host) }
      var cpu = host_cpu_load_info()
      var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: cpu) / 4)
      _ = withUnsafeMutablePointer(to: &cpu) { ptr in
        ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
        }
      }
      let ticks = cpu.cpu_ticks
      busy = Double(ticks.0) + Double(ticks.1) + Double(ticks.3)
      idle = Double(ticks.2)
      var vm = vm_statistics64()
      count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
      _ = withUnsafeMutablePointer(to: &vm) { ptr in
        ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          host_statistics64(host, HOST_VM_INFO64, $0, &count)
        }
      }
      result.ram = min(
        1,
        Double(vm.active_count + vm.wire_count + vm.compressor_page_count) * Double(getpagesize())
          / Double(ProcessInfo.processInfo.physicalMemory))
      if includeStorage,
        let d = try? URL(filePath: "/System/Volumes/Data").resourceValues(forKeys: [
          .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
        ]),
        let total = d.volumeTotalCapacity, let free = d.volumeAvailableCapacity, total > 0
      {
        result.disk = 1 - Double(free) / Double(total)
      }
    }
    var list: UnsafeMutablePointer<ifaddrs>?
    var rx = 0.0
    var tx = 0.0
    if includeStorage && getifaddrs(&list) == 0 {
      defer { freeifaddrs(list) }
      var cursor = list
      while let row = cursor?.pointee {
        cursor = row.ifa_next
        guard row.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
          row.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
          let counters = row.ifa_data?.assumingMemoryBound(to: if_data.self).pointee
        else { continue }
        rx += Double(counters.ifi_ibytes)
        tx += Double(counters.ifi_obytes)
      }
    }
    let now = Date()
    if let old = last {
      let dt = max(0.01, now.timeIntervalSince(old.date))
      result.cpu = max(0, min(1, (busy - old.busy) / max(1, busy - old.busy + idle - old.idle)))
      result.down = max(0, rx - old.rx) / dt / 1024
      result.up = max(0, tx - old.tx) / dt / 1024
    }
    last = (busy, idle, rx, tx, now)
    return result
  }
}
struct MonitorView: View {
  @Binding var latest: Sample?
  @State private var ring = Ring<Sample>(60)
  @State private var pressure: DispatchSourceMemoryPressure?
  @State private var warning = false
  @AppStorage("eco") private var eco = false
  @AppStorage("rate") private var rate = 2.0
  var body: some View {
    let series = ring.ordered
    VStack(spacing: 8) {
      if let value = series.last ?? latest {
        HStack(spacing: 20) {
          gauge("CPU", value.cpu, PanelInk.cpu)
          gauge("RAM", value.ram, PanelInk.memory)
          gauge("Disk", series.last?.disk, PanelInk.secondary)
        }
        Canvas { ctx, size in
          let area = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 6)
          for n in 0...4 {
            let y = area.minY + CGFloat(n) * area.height / 4
            var rule = Path()
            rule.move(to: CGPoint(x: area.minX, y: y))
            rule.addLine(to: CGPoint(x: area.maxX, y: y))
            ctx.stroke(rule, with: .color(.white.opacity(0.10)), lineWidth: 0.5)
          }
          for (key, color) in [(\Sample.ram, PanelInk.memory), (\Sample.cpu, PanelInk.cpu)] {
            var path = Path()
            for (i, s) in series.enumerated() {
              let position = series.count == 1 ? 1 : CGFloat(i) / CGFloat(series.count - 1)
              let point = CGPoint(
                x: area.minX + area.width * position,
                y: area.maxY - area.height * min(1, max(0, s[keyPath: key])))
              if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            guard let last = path.currentPoint else { continue }
            if key == \Sample.cpu && series.count > 1 {
              var fill = path
              fill.addLine(to: CGPoint(x: area.maxX, y: area.maxY))
              fill.addLine(to: CGPoint(x: area.minX, y: area.maxY))
              fill.closeSubpath()
              ctx.fill(fill, with: .color(color.opacity(0.10)))
            }
            ctx.stroke(
              path, with: .color(color),
              style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            ctx.fill(
              Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)),
              with: .color(color))
          }
        }.accessibilityHidden(true)
        HStack(spacing: 16) {
          if warning {
            Label("Memory pressure", systemImage: "exclamationmark.triangle.fill").foregroundStyle(
              .orange)
          }
          Spacer()
          if let current = series.last {
            Label("\(Int(current.down)) KB/s", systemImage: "arrow.down")
            Label("\(Int(current.up)) KB/s", systemImage: "arrow.up")
          }
        }.monospacedDigit().font(.callout).foregroundStyle(PanelInk.secondary)
      } else {
        ProgressView().controlSize(.small)
      }
    }.task(id: eco ? 5 : rate) {
      let sampler = Sampler()
      _ = await sampler.sample()
      try? await Task.sleep(for: .milliseconds(300))
      while !Task.isCancelled {
        let value = await sampler.sample()
        guard !Task.isCancelled else { break }
        latest = value
        ring.add(value)
        do { try await Task.sleep(for: .seconds(eco || EnergyPolicy.conserving ? 5 : rate)) } catch
        { break }
      }
    }.onAppear {
      let source = DispatchSource.makeMemoryPressureSource(
        eventMask: [.normal, .warning, .critical], queue: .main)
      source.setEventHandler { warning = pressure?.data != .normal }
      pressure = source
      source.resume()
    }.onDisappear {
      pressure?.cancel()
      pressure = nil
    }
  }
  func gauge(_ label: String, _ fraction: Double?, _ tint: Color) -> some View {
    VStack(spacing: 8) {
      HStack {
        Text(LocalizedStringKey(label)).font(.callout).foregroundStyle(PanelInk.label)
        Spacer()
        Text(fraction.map { "\(Int($0*100))%" } ?? "—").monospacedDigit().font(
          .body.weight(.medium))
      }
      GeometryReader { geo in
        Capsule().fill(.white.opacity(0.12)).overlay(alignment: .leading) {
          Capsule().fill(tint).frame(width: geo.size.width * (fraction ?? 0))
        }
      }.frame(height: 4)
    }
  }
}
