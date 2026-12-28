import SwiftUI

enum Destination: Equatable {
  case welcome, choose, tryIt
  case preferences(Pane)
}

@MainActor @Observable final class MainWindow: NSObject, NSWindowDelegate {
  var page: Destination = .welcome
  @ObservationIgnored var window: NSWindow?
  var completed: Bool { UserDefaults.standard.bool(forKey: "introCompleted") }
  func present(_ next: Destination, model: Model) {
    page = next
    if window == nil {
      let controller = NSHostingController(rootView: ApplicationView(model: model, host: self))
      let panel = NSWindow(contentViewController: controller)
      panel.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
      panel.titlebarAppearsTransparent = true
      panel.titleVisibility = .hidden
      panel.title = "HALO"
      panel.isMovableByWindowBackground = true
      panel.isReleasedWhenClosed = false
      panel.setContentSize(NSSize(width: 740, height: 540))
      panel.center()
      panel.delegate = self
      window = panel
    }
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }
  func finish() {
    UserDefaults.standard.set(true, forKey: "introCompleted")
    window?.close()
  }
  func windowWillClose(_ notification: Notification) {
    window = nil
    NSApp.setActivationPolicy(.accessory)
  }
}

struct ApplicationView: View {
  let model: Model
  let host: MainWindow
  @AppStorage("language") var language = ""
  var body: some View {
    Group {
      if case .preferences(let pane) = host.page {
        Preferences(model: model, initial: pane).id(pane)
      } else {
        Welcome(model: model, host: host)
      }
    }.frame(width: 740, height: 540)
      .environment(\.locale, language.isEmpty ? .autoupdatingCurrent : Locale(identifier: language))
  }
}

struct Brand: View {
  var body: some View {
    Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).scaledToFit()
      .accessibilityHidden(true)
  }
}
