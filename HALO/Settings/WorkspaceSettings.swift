import SwiftUI

struct WorkspaceSettings: View {
  let model: Model
  @State private var apps: [NSRunningApplication] = []
  @State private var deleting = false
  var body: some View {
    let w = model.widgets
    Section("Workspaces") {
      Picker(
        "Workspace",
        selection: Binding(get: { model.widgets.page }, set: { model.widgets.select($0) })
      ) {
        ForEach(w.spaces.indices, id: \.self) { i in Text(w.spaces[i].name).tag(i) }
      }
      if w.spaces.indices.contains(w.page) {
        let index = w.page
        let id = w.spaces[index].id
        TextField(
          "Name",
          text: Binding(
            get: { model.widgets.spaces.first(where: { $0.id == id })?.name ?? "" },
            set: { value in
              if let i = model.widgets.spaces.firstIndex(where: { $0.id == id }) {
                model.widgets.pages?[i].name = String(value.prefix(40))
              }
            }))
        HStack {
          Menu("New workspace") {
            Button("Empty") { model.widgets.create(localized("Workspace")) }
            Button("Work") {
              model.widgets.create(localized("Work"), cards: [.timer, .notes, .ai, .clipboard])
            }
            Button("System") {
              model.widgets.create(localized("System"), cards: [.monitor, .network, .power])
            }
            Button("Media") {
              model.widgets.create(localized("Media"), cards: [.music, .audio])
              model.widgets.resize(.music, .large)
            }
            Button("Daily") {
              model.widgets.create(
                localized("Daily"), cards: [.music, .power, .weather, .calendar])
            }
          }
          Menu("Switch for app") {
            ForEach(apps, id: \.processIdentifier) { app in
              if let key = app.bundleIdentifier {
                Button(app.localizedName ?? key) {
                  var map = w.bindings ?? [:]
                  map[key] = id
                  model.widgets.bindings = map
                }
              }
            }
          }
          Button(role: .destructive) {
            deleting = true
          } label: {
            Image(systemName: "trash")
          }.disabled(w.spaces.count < 2)
            .confirmationDialog("Delete workspace?", isPresented: $deleting) {
              Button("Delete", role: .destructive) { model.widgets.deleteCurrent() }
            }
        }
        ForEach((w.bindings ?? [:]).filter { $0.value == id }.keys.sorted(), id: \.self) { key in
          HStack {
            Text(key)
            Spacer()
            Button("Remove") { model.widgets.bindings?[key] = nil }
          }
        }
      }
      Text("Swipe horizontally over the grid. Disabled private widgets stay off in presets.").font(
        .caption
      ).foregroundStyle(.secondary)
    }.onAppear {
      apps = NSWorkspace.shared.runningApplications.filter {
        $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier
      }
    }
  }
}

struct CompactSettings: View {
  @AppStorage("leftActivity") var left = ""
  @AppStorage("rightActivity") var right = ""
  @AppStorage("skipMini") var skip = false
  var body: some View {
    Section("Compact notch") {
      side("Left", $left)
      side("Right", $right)
      Toggle("Open grid without mini player", isOn: $skip)
    }
  }
  func side(_ title: LocalizedStringKey, _ value: Binding<String>) -> some View {
    Picker(title, selection: value) {
      Text("Automatic").tag("")
      ForEach([Widget.music, .timer, .ai, .power, .audio]) { w in
        Text(LocalizedStringKey(w.id)).tag(w.id)
      }
    }
  }
}
