import EventKit
import SwiftUI
import UniformTypeIdentifiers

private func copyText(_ value: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(value, forType: .string)
}

struct UtilityCard: View {
  let widget: Widget
  let expanded: Bool
  var body: some View {
    switch widget {
    case .weather: ForecastCard(expanded: expanded)
    case .notes: QuickNote(expanded: expanded)
    case .calculator: CalculatorCard(expanded: expanded)
    case .eyedropper: ColorPickerCard()
    case .links: Bookmarks(expanded: expanded)
    case .world: CityClock(expanded: expanded)
    case .network: Traffic(expanded: expanded)
    case .reminders: ReminderList(expanded: expanded)
    default: EmptyView()
    }
  }
}
private struct QuickNote: View {
  let expanded: Bool
  @AppStorage("quickNote") var note = ""
  var body: some View {
    if expanded {
      TextEditor(text: $note).scrollContentBackground(.hidden).onTapGesture {}
    } else if note.isEmpty {
      Text("Write a note").foregroundStyle(.secondary)
    } else {
      Text(note).lineLimit(3)
    }
  }
}
private struct CalculatorCard: View {
  let expanded: Bool
  @AppStorage("lastCalculation") var formula = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if expanded {
        TextField("12 × (3 + 4)", text: $formula).textFieldStyle(.roundedBorder).onTapGesture {}
      } else {
        Text(formula.isEmpty ? "12 × (3 + 4)" : formula).foregroundStyle(.secondary).lineLimit(1)
      }
      if let value = Calculation.solve(formula) {
        let result = value.formatted(.number.grouping(.never).precision(.significantDigits(1...12)))
        Button {
          copyText(result)
        } label: {
          Label(result, systemImage: "doc.on.doc").font(.title2.monospacedDigit())
        }.buttonStyle(.plain)
      } else if !formula.isEmpty {
        Text("Check expression").foregroundStyle(.secondary)
      }
      if expanded {
        HStack {
          ForEach(["+", "-", "×", "÷", "(", ")"], id: \.self) { op in Button(op) { formula += op } }
          Button("Clear") { formula = "" }
        }
      }
    }
  }
}
private struct ColorPickerCard: View {
  @AppStorage("pickedColor") var hex = ""
  @State private var sampler = NSColorSampler()
  var body: some View {
    HStack {
      Button {
        sample()
      } label: {
        Image(systemName: "eyedropper").frame(width: 32, height: 32).background(
          .white.opacity(0.1), in: Circle())
      }.help("Pick color")
      if let n = Int(hex.dropFirst(), radix: 16), !hex.isEmpty {
        let r = n >> 16
        let g = (n >> 8) & 255
        let b = n & 255
        Circle().fill(Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255))
          .frame(width: 22, height: 22)
        VStack(alignment: .leading) {
          Button(hex) { copyText(hex) }
          let rgb = "rgb(\(r), \(g), \(b))"
          Button(rgb) { copyText(rgb) }.font(.caption)
        }.lineLimit(1)
      } else {
        Button("Pick color") { sample() }
      }
    }.buttonStyle(.plain)
  }
  func sample() {
    sampler.show { color in
      guard let c = color?.usingColorSpace(.sRGB) else { return }
      let components = [c.redComponent, c.greenComponent, c.blueComponent].map {
        Int((max(0, min(1, $0)) * 255).rounded())
      }
      let value = String(format: "#%02X%02X%02X", components[0], components[1], components[2])
      Task { @MainActor in
        hex = value
        copyText(value)
      }
    }
  }
}
private struct Bookmarks: View {
  let expanded: Bool
  @AppStorage("quickLinks") var saved = ""
  @State private var input = ""
  var urls: [URL] {
    saved.split(separator: "\n").compactMap { URL(string: String($0)) }.filter {
      $0.scheme == "https" || ($0.isFileURL && $0.pathExtension == "app")
    }
  }
  func add(_ url: URL) {
    if !urls.contains(url) { saved = (urls + [url]).map(\.absoluteString).joined(separator: "\n") }
    input = ""
  }
  var body: some View {
    VStack(alignment: .leading) {
      if expanded {
        HStack {
          TextField("https://", text: $input).onTapGesture {}
          Button("Add") {
            if let url = URL(string: input), url.scheme == "https", url.host != nil { add(url) }
          }
          .disabled(URL(string: input)?.scheme != "https" || URL(string: input)?.host == nil)
          Button("Add app") {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.applicationBundle]
            panel.directoryURL = URL(filePath: "/Applications")
            panel.begin { response in if response == .OK, let url = panel.url { add(url) } }
          }
        }
      }
      if urls.isEmpty { Text("Add a link or app").foregroundStyle(.secondary) }
      ScrollView {
        VStack(alignment: .leading) {
          ForEach(urls, id: \.self) { url in
            HStack {
              Button {
                NSWorkspace.shared.open(url)
              } label: {
                Label(
                  url.isFileURL
                    ? url.deletingPathExtension().lastPathComponent
                    : (expanded ? url.absoluteString : url.host ?? ""),
                  systemImage: url.isFileURL ? "app" : "globe"
                ).lineLimit(1)
              }
              Spacer()
              if expanded {
                Button("Remove") {
                  saved = urls.filter { $0 != url }.map(\.absoluteString).joined(separator: "\n")
                }
              }
            }
          }
        }
      }
    }
  }
}
private struct CityClock: View {
  let expanded: Bool
  @AppStorage("zones") var saved = "Europe/Moscow Asia/Tokyo America/New_York"
  @State private var query = ""
  func city(_ name: String) -> String {
    localized(
      (name.split(separator: "/").last.map(String.init) ?? name).replacingOccurrences(
        of: "_", with: " "))
  }
  var zones: [String] { saved.split(separator: " ").map(String.init) }
  var body: some View {
    VStack {
      if expanded {
        HStack {
          TextField("City", text: $query).onTapGesture {}
          Menu("Add") {
            ForEach(
              TimeZone.knownTimeZoneIdentifiers.filter {
                !zones.contains($0)
                  && (query.isEmpty || $0.localizedCaseInsensitiveContains(query)
                    || city($0).localizedCaseInsensitiveContains(query))
              }, id: \.self
            ) { zone in
              Button(zone) {
                saved = (zones + [zone]).joined(separator: " ")
                query = ""
              }
            }
          }
        }
      }
      TimelineView(.everyMinute) { context in
        ScrollView {
          ForEach(zones, id: \.self) { name in
            if let zone = TimeZone(identifier: name) {
              HStack {
                Text(city(name)).lineLimit(1)
                Spacer()
                Text(context.date, style: .time).environment(\.timeZone, zone).monospacedDigit()
                if expanded {
                  Button("Remove") { saved = zones.filter { $0 != name }.joined(separator: " ") }
                }
              }
            }
          }
        }
      }
    }
  }
}
private struct Traffic: View {
  let expanded: Bool
  @State private var readings: [Sample] = []
  @AppStorage("eco") private var eco = false
  var body: some View {
    VStack(alignment: .leading) {
      if let last = readings.last {
        ForEach([true, false], id: \.self) { down in
          let value = down ? last.down : last.up
          Label(
            ByteCountFormatter.string(fromByteCount: Int64(value * 1024), countStyle: .decimal)
              + "/s", systemImage: down ? "arrow.down" : "arrow.up"
          ).monospacedDigit().foregroundStyle(down ? Color.mint : Color.cyan)
        }
        if expanded {
          let peak = readings.reduce(1.0) { max($0, $1.down, $1.up) }
          HStack(alignment: .bottom, spacing: 2) {
            ForEach(readings.indices, id: \.self) { i in
              HStack(alignment: .bottom, spacing: 1) {
                Rectangle().fill(.mint).frame(width: 3, height: 1 + 64 * readings[i].down / peak)
                Rectangle().fill(.cyan).frame(width: 3, height: 1 + 64 * readings[i].up / peak)
              }
            }
          }.frame(height: 68, alignment: .bottom)
        }
      } else {
        Text("Measuring…").foregroundStyle(.secondary)
      }
    }.task(id: eco) {
      let sampler = Sampler()
      _ = await sampler.sample(networkOnly: true)
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(eco || EnergyPolicy.conserving ? 4 : 1)) } catch {
          return
        }
        let next = await sampler.sample(networkOnly: true)
        readings = Array(readings.suffix(39)) + [next]
      }
    }
  }
}
private struct ReminderList: View {
  let expanded: Bool
  @State private var store = EKEventStore()
  @State private var titles: [String]?
  @State private var denied = false
  @State private var token: Any?
  func refresh() {
    guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
      titles = nil
      return
    }
    if let token { store.cancelFetchRequest(token) }
    let predicate = store.predicateForIncompleteReminders(
      withDueDateStarting: nil, ending: nil, calendars: nil)
    token = store.fetchReminders(matching: predicate) { rows in
      let names = rows?.prefix(50).compactMap { $0.title } ?? []
      Task { @MainActor in titles = names }
    }
  }
  var body: some View {
    Group {
      if let titles {
        if titles.isEmpty {
          Text("No open reminders").foregroundStyle(.secondary)
        } else {
          ScrollView {
            VStack(alignment: .leading) {
              ForEach(titles.indices, id: \.self) { i in
                Label(titles[i], systemImage: "circle").lineLimit(1)
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      } else if denied {
        Text("Allow reminders in System Settings").font(.caption)
      } else {
        Button("Allow reminders") {
          Task {
            denied = (try? await store.requestFullAccessToReminders()) != true
            refresh()
          }
        }
      }
    }.onAppear { refresh() }.onReceive(
      NotificationCenter.default.publisher(for: .EKEventStoreChanged, object: store)
    ) { _ in refresh() }
    .onDisappear { if let token { store.cancelFetchRequest(token) } }
  }
}
