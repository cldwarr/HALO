#if DEBUG
  import SwiftUI
  import os

  enum MorphProbe {
    private static let trace = OSAllocatedUnfairLock<[CGSize]?>(initialState: nil)
    static func begin() { trace.withLock { $0 = [] } }
    static func record(_ size: CGSize) {
      trace.withLock { values in
        if let count = values?.count, count < 256, values?.last != size { values?.append(size) }
      }
    }
    static func finish() -> [CGSize] {
      trace.withLock { values in
        defer { values = nil }
        return values ?? []
      }
    }
  }
  @MainActor private final class MenuProbe: NSObject {
    var titles: [String] = []
    @objc func opened(_ note: Notification) {
      guard let menu = note.object as? NSMenu else { return }
      titles = menu.items.map(\.title)
      menu.perform(
        #selector(NSMenu.cancelTracking), with: nil, afterDelay: 0.15,
        inModes: [.eventTracking, .default])
    }
  }
  extension Coordinator {
    func snapshot(_ view: NSView, _ title: String) async {
      try? await Task.sleep(for: .milliseconds(900))
      view.layoutSubtreeIfNeeded()
      guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        fatalError("Missing bitmap")
      }
      view.cacheDisplay(in: view.bounds, to: bitmap)
      let file = URL(filePath: FileManager.default.currentDirectoryPath).appending(
        path: "build/\(title).png")
      try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
      print("Rendered", title)
    }
    private func checkTourDrag(_ window: NSWindow) async {
      let old = model.widgets
      let x = window.frame.width / 2
      let y = window.frame.height - 208
      for (type, dx) in [
        (NSEvent.EventType.leftMouseDown, -108.0), (.leftMouseDragged, -80.0),
        (.leftMouseDragged, 104.0), (.leftMouseUp, 104.0),
      ] {
        let event = NSEvent.mouseEvent(
          with: type, location: CGPoint(x: x + dx, y: y), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 9, clickCount: 1, pressure: 1)!
        window.sendEvent(event)
        try? await Task.sleep(for: .milliseconds(80))
      }
      precondition(model.widgets.cards.first == old.cards[1], "Tour drag failed")
      model.widgets = old
      print("Tour swap OK")
    }
    private func checkMorph(_ view: NSView) async {
      let grid = model.size
      func sample() -> Int {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
          fatalError("Missing bitmap")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let x = bitmap.pixelsWide / 2
        let scale = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        for leading in [true, false] {
          let rect = DisplayLayout.controlFrame(panel: model.size, leading: leading)
          let pixel = bitmap.colorAt(x: x + Int(rect.midX * scale), y: Int(rect.midY * scale))
          let visible = (pixel?.alphaComponent ?? 0) > 0.5
          precondition(visible == (!leading || model.selected == nil), "Unexpected control island")
        }
        var low = 0
        var high = bitmap.pixelsHigh
        while low + 1 < high {
          let y = (low + high) / 2
          if (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 { low = y } else { high = y }
        }
        return Int((CGFloat(high) / scale).rounded())
      }
      for destination: Widget? in [.actions, nil] {
        let start = model.size
        MorphProbe.begin()
        model.selected = destination
        try? await Task.sleep(for: .milliseconds(850))
        let frames = MorphProbe.finish()
        let end = model.size
        let intermediate = frames.filter { frame in
          let width = frame.width - 16
          return width > min(start.width, end.width) && width < max(start.width, end.width)
            && frame.height > min(start.height, end.height)
            && frame.height < max(start.height, end.height)
        }
        print("Navigation", start, "to", end, "intermediate sizes", intermediate.count)
        if abs(start.width - end.width) > 1 && abs(start.height - end.height) > 1 {
          precondition(!intermediate.isEmpty, "No intermediate geometry")
        }
        precondition(abs(CGFloat(sample()) - model.size.height) <= 1)
      }
      model.selected = .actions
      try? await Task.sleep(for: .milliseconds(90))
      model.selected = nil
      try? await Task.sleep(for: .milliseconds(780))
      precondition(model.size == grid && abs(CGFloat(sample()) - grid.height) <= 1)
      print("Rapid reversal OK")
    }
    private func checkCardClicks(_ overlay: Overlay) async {
      let panel = overlay.panel
      let plan = model.cardPlan
      let cell = plan.frames[model.widgets.cards.firstIndex(of: .timer)!]
      let y = panel.frame.height - model.layout.cardTop(model.style)
      let left = panel.frame.width / 2 - plan.width / 2
      func click(_ x: CGFloat, _ top: CGFloat) async {
        let local = CGPoint(x: x, y: y - top)
        overlay.track(panel.convertPoint(toScreen: local))
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          panel.sendEvent(
            NSEvent.mouseEvent(
              with: type, location: local, modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
              context: nil, eventNumber: 5, clickCount: 1, pressure: 1)!)
        }
        try? await Task.sleep(for: .milliseconds(560))
      }
      await click(left + cell.maxX - 68, cell.minY + 62)
      precondition(
        model.timers.items.first?.deadline == nil && model.selected == nil,
        "Pause opened card or did not pause")
      await click(left + cell.minX + 48, cell.minY + 62)
      precondition(model.selected == .timer, "Timer body did not expand")
      await click(panel.frame.width / 2, 18)
      precondition(model.selected == nil && model.engine.expanded, "Header did not collapse")
      await click(left + cell.maxX - 68, cell.minY + 62)
      precondition(
        model.timers.items.first?.deadline != nil && model.selected == nil, "Resume failed")
      await click(left + cell.midX, cell.minY + 18)
      precondition(model.selected == .timer, "Header did not open")
      let detailLeft = panel.frame.width / 2 - (model.size.width - 32) / 2
      let timers = model.timers.items
      await click(detailLeft + 40, 43)
      precondition(
        model.selected == .timer && model.timers.items.count == timers.count + 1,
        "Preset click collapsed widget")
      model.timers.items = timers
      model.timers.schedule()
      await click(panel.frame.width / 2, 135)
      precondition(model.selected == nil && model.engine.expanded, "Body did not collapse")
      // Search appears only when the history has entries.
      let fixture = Clip(label: "Example", data: Data("Example".utf8), type: .string)
      model.history.items = [fixture]
      model.selected = .clipboard
      try? await Task.sleep(for: .milliseconds(600))
      await click(detailLeft + 90, 43)
      precondition(model.selected == .clipboard, "Search click collapsed widget")
      model.history.items.removeAll()
      model.selected = .music
      precondition(model.playback.player == nil)
      model.playback.track = Track(
        title: "Test", artist: "HALO", playing: false, duration: 200, position: 30, volume: 50)
      await snapshot(panel.contentView!, "PlayerControls")
      await click(panel.frame.width / 2 + 74, 143)
      precondition(model.selected == .music, "Seek click collapsed widget")
      await click(detailLeft + 70, 120)
      precondition(model.selected == nil && model.engine.expanded, "Artwork did not collapse")
      model.playback.track = nil
      print("Expanded controls and body return OK")
      overlay.track(CGPoint(x: panel.frame.minX, y: panel.frame.minY))
      model.open()
      print("Card body, header and timer controls OK")
    }
    private func checkResize(_ overlay: Overlay) async {
      let f = overlay.panel.frame
      let plan = model.cardPlan
      guard let index = model.widgets.cards.firstIndex(of: .actions) else {
        fatalError("Missing Actions")
      }
      let cell = plan.frames[index]
      let point = CGPoint(
        x: f.midX - plan.width / 2 + cell.midX,
        y: f.maxY - model.layout.cardTop(model.style) - 19 - cell.minY)
      overlay.track(point)
      precondition(!overlay.panel.ignoresMouseEvents)
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(
          with: type, location: overlay.panel.convertPoint(fromScreen: point), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.panel.windowNumber,
          context: nil, eventNumber: 3, clickCount: 1, pressure: 1)!
        overlay.panel.sendEvent(event)
      }
      try? await Task.sleep(for: .milliseconds(800))
      precondition(
        model.selected == .actions && model.engine.expanded, "Collapsed while stationary")
      precondition(overlay.panel.ignoresMouseEvents && overlay.inside)
      let center = CGPoint(x: f.midX, y: f.maxY - model.layout.cardTop(model.style) - 52)
      for fraction in [0.12, 0.28, 0.55, 1.0] {
        overlay.track(
          CGPoint(
            x: point.x + (center.x - point.x) * fraction,
            y: point.y + (center.y - point.y) * fraction))
        try? await Task.sleep(for: .milliseconds(400))
        precondition(model.selected == .actions && model.engine.expanded)
      }
      precondition(!overlay.panel.ignoresMouseEvents)
      overlay.track(point)
      precondition(!overlay.inside && overlay.panel.ignoresMouseEvents)
      // Allow the configured merge animation and scheduling latency after the 320 ms exit delay.
      for _ in 0..<40 where model.engine.expanded {
        try? await Task.sleep(for: .milliseconds(25))
      }
      precondition(
        !model.engine.expanded,
        "Did not resume normal auto-hide, menu depth \(model.menuDepth), merging \(model.merging)")
      model.open()
      try? await Task.sleep(for: .milliseconds(500))
      overlay.track(point)
      model.selected = .actions
      try? await Task.sleep(for: .milliseconds(120))
      overlay.outsideClick()
      try? await Task.sleep(for: .milliseconds(500))
      precondition(!model.engine.expanded && !overlay.inside)
      model.open()
      print("Slow pointer, click-through and exit OK")
    }
    private func checkIslands(_ overlay: Overlay) async {
      let panel = overlay.panel
      let f = panel.frame
      let size = model.size
      func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: f.midX + x, y: f.maxY - y)
      }
      for leading in [true, false] {
        let rect = DisplayLayout.controlFrame(panel: size, leading: leading)
        overlay.track(point(rect.midX, size.height - 12))
        overlay.track(point(rect.midX, size.height + 4))
        try? await Task.sleep(for: .milliseconds(430))
        precondition(overlay.inside && panel.ignoresMouseEvents && model.engine.expanded)
        overlay.track(point(rect.midX, rect.midY))
        precondition(overlay.inside && !panel.ignoresMouseEvents)
      }
      overlay.track(point(0, size.height + 24))
      precondition(panel.ignoresMouseEvents)
      for leading in [true, false] {
        let rect = DisplayLayout.controlFrame(panel: model.size, leading: leading)
        let p = point(leading ? rect.minX + 20 : rect.maxX - 20, rect.midY)
        overlay.track(p)
        let original = model.grid
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          panel.sendEvent(
            NSEvent.mouseEvent(
              with: type, location: panel.convertPoint(fromScreen: p), modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
              context: nil, eventNumber: 7, clickCount: 1, pressure: 1)!)
        }
        try? await Task.sleep(for: .milliseconds(500))
        if leading {
          precondition(
            model.grid != original && model.engine.expanded, "Layout island click missed")
          model.grid = original
          model.open()
          try? await Task.sleep(for: .milliseconds(600))
        } else {
          precondition(!model.engine.expanded, "Close island click missed")
        }
      }
      overlay.track(f.origin)
      model.open()
      try? await Task.sleep(for: .milliseconds(600))
      let before = model.size
      model.close()
      if model.merging {
        try? await Task.sleep(for: .milliseconds(50))
        precondition(model.engine.expanded && model.size == before)
        overlay.track(point(0, model.layout.cardTop(model.style) + 32))
        try? await Task.sleep(for: .milliseconds(360))
        precondition(model.engine.expanded && !model.merging && model.size == before)
        print("Merge interrupted by hover OK")
      } else {
        model.open()
        try? await Task.sleep(for: .milliseconds(400))
      }
      print("Control islands, gap, layout and close OK")
    }
    private func checkClipboard() async {
      let board = NSPasteboard.withUniqueName()
      defer { board.releaseGlobally() }
      let history = History(board: board) { "test.halo.editor" }
      func write(_ value: String, marker: String? = nil, source: String? = nil) {
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString(value, forType: .string)
        if let marker { item.setString("1", forType: .init(marker)) }
        if let source { item.setString(source, forType: .init("org.nspasteboard.source")) }
        precondition(board.writeObjects([item]))
      }
      func tick() async { try? await Task.sleep(for: .milliseconds(650)) }
      write("before")
      history.configure(true)
      await tick()
      precondition(history.items.isEmpty)
      write("first")
      await tick()
      precondition(history.items.first?.label == "first")
      history.items[0].pinned = true
      write("first")
      await tick()
      precondition(history.items.count == 1 && history.items[0].pinned)
      for type in ["ConcealedType", "TransientType", "ConfidentialType"] {
        write("skip", marker: "org.nspasteboard." + type)
        await tick()
        precondition(history.items.count == 1)
      }
      write("skip", source: "com.agilebits.onepassword7")
      await tick()
      precondition(history.items.count == 1)
      history.copy(history.items[0])
      await tick()
      precondition(board.string(forType: .string) == "first" && history.items.count == 1)
      history.configure(false)
      write("after")
      await tick()
      precondition(history.items.isEmpty)
      print("Automatic clipboard, privacy filters, deduplication and shutdown OK")
    }
    private func checkFive(_ overlay: Overlay, _ view: NSView) async {
      let f = overlay.panel.frame
      model.style = .bridge
      model.grid = .square
      model.close()
      precondition(overlay.acceptsFiles(at: CGPoint(x: f.width / 2, y: f.height - 4)))
      precondition(!overlay.acceptsFiles(at: CGPoint(x: 2, y: f.height - 4)))
      overlay.track(CGPoint(x: f.midX, y: f.maxY - model.layout.cameraHeight - 22))
      precondition(model.approaching && !model.engine.expanded)
      overlay.track(f.origin)
      let dragBoard = NSPasteboard.withUniqueName()
      defer { dragBoard.releaseGlobally() }
      let testFiles = [
        URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "README.md"),
        URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "DESIGN.md"),
      ]
      precondition(dragBoard.writeObjects(testFiles as [NSURL]))
      precondition(
        overlay.importFiles(from: dragBoard, at: CGPoint(x: f.width / 2, y: f.height - 4)))
      precondition(model.selected == .shelf && model.shelf.items.count == 2)
      precondition(
        model.shelf.items.allSatisfy { FileManager.default.isReadableFile(atPath: $0.url.path) })
      model.shelf.items = []
      model.open()
      await snapshot(view, "FiveDefault")
      let old = model.widgets.cards
      let plan = model.cardPlan
      let cell = plan.frames[0]
      let p = CGPoint(
        x: f.midX - plan.width / 2 + cell.maxX - 6,
        y: f.maxY - model.layout.cardTop(model.style) - 48)
      func drag(_ point: CGPoint, _ delta: CGFloat) async {
        overlay.track(point)
        for (type, dx) in [
          (NSEvent.EventType.leftMouseDown, CGFloat.zero),
          (.leftMouseDragged, delta * 0.18), (.leftMouseDragged, delta), (.leftMouseUp, delta),
        ] {
          let start = overlay.panel.convertPoint(fromScreen: point)
          overlay.panel.sendEvent(
            NSEvent.mouseEvent(
              with: type,
              location: CGPoint(x: start.x + dx, y: start.y), modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime,
              windowNumber: overlay.panel.windowNumber,
              context: nil, eventNumber: 8, clickCount: 1, pressure: 1)!)
          try? await Task.sleep(for: .milliseconds(95))
        }
        try? await Task.sleep(for: .milliseconds(450))
      }
      await drag(p, 60)
      precondition(model.widgets.size(old[0]) == .large, "Resize handle")
      precondition(model.widgets.cards == old && model.selected == nil, "Resize reordered cards")
      model.widgets.resize(old[1], .small)
      model.editingCards = true
      await snapshot(view, "FiveEdit")
      let first = model.cardPlan.frames[0]
      let small = CGPoint(
        x: f.width / 2 - model.cardPlan.width / 2 + first.midX - 54,
        y: f.height - model.layout.cardTop(model.style) - 64)
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        overlay.panel.sendEvent(
          NSEvent.mouseEvent(
            with: type, location: small, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: overlay.panel.windowNumber,
            context: nil, eventNumber: 8, clickCount: 1, pressure: 1)!)
      }
      try? await Task.sleep(for: .milliseconds(350))
      precondition(model.widgets.size(old[0]) == .small, "Editing mode size button")
      model.widgets.resize(old[0], .large)
      model.editingCards = false
      await snapshot(view, "FiveMixed")
      model.widgets.setTitle(.music, visible: false)
      precondition(model.widgets.hiddenTitles.contains(.music))
      model.widgets.setTitle(.music, visible: true)
      model.selected = .music
      model.playback.track = Track(
        title: "Night Drive", artist: "HALO", playing: true,
        duration: 255, position: 72, volume: 62)
      if let image = NSApp.applicationIconImage.cgImage(
        forProposedRect: nil, context: nil, hints: nil)
      {
        model.playback.cover = Cover(image: image, rgb: [98, 134, 179])
      }
      await snapshot(view, "FivePlayer")
      model.updateCompact()
      overlay.track(f.origin)
      model.close()
      await snapshot(view, "FivePlaying")
      model.playback.track = nil
      model.playback.cover = nil
      model.updateCompact()
      model.hardware.charge = AccessoryCharge(left: 64, right: 59, caseLevel: 80, device: nil)
      model.hardware.output = "AirPods"
      model.feed.latest = Activity(
        source: .codex, status: .running, task: "Build", project: "HALO", seconds: 12)
      for item in [Widget.clipboard, .power, .audio, .ai] {
        model.engine.push(Notice(source: item, text: item.id, priority: 1))
        await snapshot(view, "Five" + item.rawValue)
        precondition(model.liveNotice?.source == item)
        model.engine.queue = []
      }
      print("Approach, drop zone, resizing, editing, music and live indicators OK")
    }
    func smoke() {
      Task {
        if ProcessInfo.processInfo.environment["HALO_TEST_CLIPBOARD"] != nil {
          await checkClipboard()
          NSApp.terminate(nil)
          return
        }
        guard let overlay, let view = overlay.panel.contentView else { fatalError("Missing panel") }
        let path = Silhouette(radius: 28).path(in: CGRect(x: -258, y: 0, width: 516, height: 252))
        precondition(
          path.contains(CGPoint(x: -240, y: 100)) && path.contains(CGPoint(x: 240, y: 100)))
        precondition(
          !path.contains(CGPoint(x: -248, y: 250)) && !path.contains(CGPoint(x: 248, y: 250)))
        precondition(!path.contains(CGPoint(x: 290, y: 25)))
        print("Hit regions OK")
        model.hover(true)
        model.hover(false)
        try? await Task.sleep(for: .milliseconds(500))
        precondition(!model.engine.expanded)
        guard let screen = overlay.panel.screen else { fatalError("No screen") }
        precondition(
          overlay.panel.frame.maxY
            == (model.layout.physical ? screen.frame.maxY : screen.visibleFrame.maxY))
        let f = overlay.panel.frame
        if ProcessInfo.processInfo.environment["HALO_TEST_SEVEN"] != nil {
          let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
          try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
          let original = URL(filePath: FileManager.default.currentDirectoryPath).appending(
            path: "Artwork/HALO.png")
          var copies: [URL] = []
          for format in OutputFormat.allCases {
            let file = try! await FileTools.shared.convert(original, as: format, folder: dir)
            precondition(NSImage(contentsOf: file) != nil)
            copies.append(file)
          }
          let zip = try! await FileTools.shared.archive(copies, folder: dir)
          let data = try! Data(contentsOf: zip)
          precondition(data.starts(with: [80, 75]))
          try? FileManager.default.removeItem(at: dir)
          model.widgets.create(
            "Test", cards: [.disk, .awake, .focus, .developer, .currency, .downloads])
          model.widgets.tall = [.disk]
          model.open()
          await snapshot(view, "SevenGrid")
          model.transfer.active = true
          model.agenda.imminent = Date.now.addingTimeInterval(400)
          model.updateCompact()
          model.cycle(1)
          precondition(model.pinnedActivity == .calendar)
          print("Seven grid, activities, PNG, JPEG, WebP and ZIP OK")
          NSApp.terminate(nil)
          return
        }
        if ProcessInfo.processInfo.environment["HALO_TEST_SIX"] != nil {
          let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
          let archive = ClipArchive(folder: folder)
          let color = Clip(label: "#abc", data: Data("#abc".utf8), type: .string)
          precondition(color.colorValue == 0xaabbcc)
          precondition(
            Clip(label: "rgb(255, 0, 128)", data: Data(), type: .string).colorValue == 0xff0080)
          precondition(
            Clip(label: "func example()", data: Data(), type: .string).symbol.contains("chevron"))
          archive.write([color]) { precondition(!$0) }
          let restored: [Clip]? = await withCheckedContinuation { c in
            archive.load { c.resume(returning: $0) }
          }
          precondition(restored?.first?.data == color.data)
          archive.write([]) { precondition(!$0) }
          archive.flush()
          precondition(
            !FileManager.default.fileExists(atPath: folder.appending(path: "History.plist").path))
          try? FileManager.default.removeItem(at: folder)
          model.style = .bridge
          model.widgets.create(
            "Test", cards: [.weather, .notes, .network, .calculator, .links, .eyedropper, .world])
          model.open()
          await snapshot(view, "SixGrid")
          for item in [Widget.world, .calculator, .weather, .network, .links] {
            model.selected = item
            await snapshot(view, "Six" + item.id)
          }
          model.widgets.select(0)
          precondition(model.selected == nil && model.widgets.cards.count == 4)
          model.close()
          try? await Task.sleep(for: .milliseconds(400))
          model.notify(.audio, "64%", 2, symbol: "speaker.wave.2.fill", level: 0.64)
          await snapshot(view, "SixHUD")
          model.engine.queue = []
          model.playback.track = Track(
            title: "Night Drive", artist: "HALO", playing: true, duration: 255, position: 72,
            volume: 62)
          model.updateCompact()
          model.engine.hovering = true
          await snapshot(view, "SixMini")
          model.hover(true)
          try? await Task.sleep(for: .milliseconds(320))
          precondition(model.mini && !model.engine.expanded)
          try? await Task.sleep(for: .milliseconds(750))
          precondition(model.engine.expanded)
          print("HALO 0.6 archive, pages, utility cards, HUD and hover OK")
          NSApp.terminate(nil)
          return
        }
        if ProcessInfo.processInfo.environment["HALO_TEST_FIVE"] != nil {
          await checkFive(overlay, view)
          NSApp.terminate(nil)
          return
        }
        if let run = ProcessInfo.processInfo.environment["HALO_TEST_FRAMES"] {
          model.widgets.pinned = Set(model.widgets.active)
          model.grid = .square
          model.style = .bridge
          let drops = ProcessInfo.processInfo.environment["HALO_TEST_DROPS"] != nil
          if !drops { model.open() }
          try? await Task.sleep(for: .milliseconds(3600))
          for widget in [Widget.actions, nil] {
            let prefix = widget == nil ? "back" : "open"
            let start = ProcessInfo.processInfo.systemUptime
            if drops {
              if widget == nil { model.close() } else { model.open() }
            } else {
              model.selected = widget
            }
            var elapsed = 0
            while elapsed < (drops ? 4900 : 3400) {
              try? await Task.sleep(for: .milliseconds(125))
              elapsed = Int(1000 * (ProcessInfo.processInfo.systemUptime - start))
              guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                fatalError()
              }
              view.cacheDisplay(in: view.bounds, to: bitmap)
              let file = URL(filePath: FileManager.default.currentDirectoryPath)
                .appending(path: "build/frames-\(run)-\(prefix)-\(elapsed).png")
              try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
            }
          }
          NSApp.terminate(nil)
          return
        }
        if ProcessInfo.processInfo.environment["HALO_TEST_MORPH"] != nil {
          model.widgets.pinned = Set(model.widgets.active)
          model.open()
          for style in NotchStyle.allCases {
            model.style = style
            try? await Task.sleep(for: .milliseconds(900))
            await checkMorph(view)
          }
          NSApp.terminate(nil)
          return
        }
        if ProcessInfo.processInfo.environment["HALO_TEST_CLICK"] != nil {
          model.widgets.pinned = Set(model.widgets.active)
          model.timers.start(25)
          model.open()
          try? await Task.sleep(for: .milliseconds(700))
          await checkCardClicks(overlay)
          await checkResize(overlay)
          NSApp.terminate(nil)
          return
        }
        let quick = ProcessInfo.processInfo.environment["HALO_TEST_DRAG"] != nil
        if !quick {
          for (page, name) in [
            (Destination.welcome, "Intro"), (.choose, "Choose"), (.tryIt, "Try"),
            (.preferences(.appearance), "Appearance"),
            (.preferences(.widgets), "WidgetSettings"), (.preferences(.motion), "Motion"),
            (.preferences(.performance), "Performance"), (.preferences(.privacy), "Privacy"),
            (.preferences(.notices), "Notices"), (.preferences(.general), "General"),
            (.preferences(.about), "About"),
          ] {
            present(page)
            if let content = main.window?.contentView { await snapshot(content, name) }
            if page == .tryIt, let window = main.window { await checkTourDrag(window) }
          }
          main.window?.close()
          if model.layout.physical {
            model.style = .bridge
            model.close()
            try? await Task.sleep(for: .milliseconds(260))
            precondition(model.engine.mode == .idle)
            let idle = CGRect(
              origin: .zero,
              size: CGSize(
                width: model.size.width + 16, height: model.size.height))
            precondition(model.outline.path(in: idle).isEmpty)
            await snapshot(view, "BridgeIdle")
            let camera = CGPoint(x: overlay.panel.frame.midX, y: overlay.panel.frame.maxY - 8)
            overlay.track(camera)
            precondition(overlay.inside && overlay.panel.ignoresMouseEvents)
            overlay.track(overlay.panel.frame.origin)
            model.close()
            print("Bridge idle transparency and hover OK")
          }
          model.timers.start(25)
          let f = overlay.panel.frame
          let cx = f.midX
          for style in NotchStyle.allCases {
            model.style = style
            model.grid = .square
            model.close()
            await snapshot(view, style.rawValue + "Compact")
            precondition(model.engine.mode == .compact)
            if style == .bridge && model.layout.physical {
              let w = model.layout.width
              let path = model.outline.path(
                in: CGRect(
                  x: -w / 2 - 8, y: 0, width: model.size.width + 16, height: model.size.height))
              for sign in [-1.0, 1.0] {
                let bottom = model.size.height - 1
                precondition(!path.contains(CGPoint(x: sign * (w / 2 - 1), y: bottom)))
                precondition(path.contains(CGPoint(x: sign * (w / 2 - 14), y: bottom)))
              }
              for y in 1...Int(model.layout.cameraHeight + 12) {
                for sign in [-1.0, 1.0] {
                  precondition(path.contains(CGPoint(x: sign * (w / 2 - 0.1), y: CGFloat(y))))
                  precondition(!path.contains(CGPoint(x: sign * (w / 2 + 0.1), y: CGFloat(y))))
                }
              }
            }
            if model.layout.physical {
              overlay.track(CGPoint(x: cx, y: f.maxY - 10))
              precondition(overlay.inside && overlay.panel.ignoresMouseEvents)
              try? await Task.sleep(for: .milliseconds(900))
              precondition(
                model.engine.expanded,
                "Hover failed, menu depth \(model.menuDepth), inside \(overlay.inside)")
            } else {
              model.open()
            }
            await snapshot(view, style.rawValue + "Square")
            if model.layout.physical {
              let neighbor = CGPoint(x: cx + model.layout.width / 2 + 12, y: f.maxY - 10)
              overlay.track(neighbor)
              precondition(overlay.panel.ignoresMouseEvents == (style == .bridge))
              overlay.track(CGPoint(x: cx - 140, y: f.maxY - 110))
              precondition(!overlay.panel.ignoresMouseEvents)
              overlay.track(CGPoint(x: cx, y: f.maxY - 10))
            }
            model.grid = .row
            await snapshot(view, style.rawValue + "Row")
            if style == .bridge && model.layout.physical {
              let s = model.size
              let path = model.outline.path(
                in: CGRect(x: -s.width / 2 - 8, y: 0, width: s.width + 16, height: s.height))
              let radius = model.corner
              let centerY = model.layout.contentInset(.bridge) + radius
              for sign in [-1.0, 1.0] {
                for step in 1...8 {
                  let angle = CGFloat(step) * .pi / 18
                  func point(_ distance: CGFloat) -> CGPoint {
                    CGPoint(
                      x: sign * (s.width / 2 - radius + distance * cos(angle)),
                      y: centerY - distance * sin(angle))
                  }
                  @MainActor func lower(_ distance: CGFloat) -> CGPoint {
                    let p = point(distance)
                    return CGPoint(x: p.x, y: s.height - (p.y - model.layout.contentInset(.bridge)))
                  }
                  precondition(path.cgPath.contains(lower(radius - 0.25)))
                  precondition(!path.cgPath.contains(lower(radius + 0.25)))
                  precondition(path.cgPath.contains(point(radius - 0.25)))
                  precondition(!path.cgPath.contains(point(radius + 0.25)))
                }
              }
              print("Concentric bridge corners OK")
              for x in stride(from: model.layout.width / 2 + 11, to: s.width / 2 - radius, by: 1) {
                for sign in [-1.0, 1.0] {
                  precondition(
                    !path.contains(CGPoint(x: sign * x, y: model.layout.cameraHeight + 9.9)))
                  precondition(
                    path.contains(CGPoint(x: sign * x, y: model.layout.cameraHeight + 10.1)))
                }
              }
              for y in 1..<Int(model.layout.cameraHeight + 30) {
                precondition(path.contains(CGPoint(x: 0, y: y)))
                if CGFloat(y) < model.layout.cameraHeight {
                  precondition(
                    !path.contains(CGPoint(x: model.layout.width / 2 + 1, y: CGFloat(y))))
                }
              }
            }
            overlay.track(CGPoint(x: f.minX, y: f.minY))
            model.close()
          }
          model.grid = .square
          model.open()
          model.widgets.pinned = [.music, .shelf, .power, .actions]
          await snapshot(view, "MoreCards")
          let original = model.widgets
          var sample = original
          sample.pin(.clipboard, true)
          sample.pin(.ai, true)
          sample.pinned = [.music, .shelf, .clipboard, .ai]
          model.widgets = sample
          await snapshot(view, "SelectedCards")
          model.grid = .row
          await snapshot(view, "SelectedRow")
          model.widgets = original
          model.grid = .square
          model.widgets.pinned = nil
          print("Both styles and grids OK")
        }
        model.open()
        let base = model.widgets
        if !quick {
          for n in [0, 1, 2, 3, 5, 7] {
            model.widgets.pinned = Set(base.active.prefix(n))
            await snapshot(view, "Grid\(n)")
          }
          await checkMorph(view)
          await checkCardClicks(overlay)
          await checkResize(overlay)
          model.grid = .row
          await snapshot(view, "Row7")
          model.grid = .square
          model.widgets = base
        }
        await snapshot(view, "BeforeDrag")
        await checkIslands(overlay)
        let plan = model.cardPlan
        let start = f.width / 2 - plan.width / 2 + 75
        let end = start + plan.frames[1].minX
        let top = f.height - model.layout.cardTop(model.style)
        for offset: CGFloat in [48, 19, 96] {
          let y = top - offset
          overlay.track(CGPoint(x: f.minX + start, y: f.minY + y))
          precondition(model.engine.expanded, "Panel closed between drags")
          let before = model.widgets.cards
          for (type, x) in [
            (NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, start + 12),
            (.leftMouseDragged, end), (.leftMouseUp, end),
          ] {
            let event = NSEvent.mouseEvent(
              with: type, location: CGPoint(x: x, y: y), modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime,
              windowNumber: overlay.panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1,
              pressure: 1)!
            overlay.panel.sendEvent(event)
            try? await Task.sleep(for: .milliseconds(70))
          }
          precondition(
            model.widgets.cards[0] == before[1] && model.widgets.cards[1] == before[0],
            "Swap failed at offset \(offset)")
          precondition(model.selected == nil, "Dragging expanded card")
          print("Drag swap OK", offset)
          try? await Task.sleep(for: .milliseconds(450))
        }
        let y = top - 48
        model.open()
        try? await Task.sleep(for: .milliseconds(650))
        overlay.track(CGPoint(x: f.minX + start, y: f.minY + y))
        let probe = MenuProbe()
        NotificationCenter.default.addObserver(
          probe, selector: #selector(MenuProbe.opened), name: NSMenu.didBeginTrackingNotification,
          object: nil)
        overlay.panel.sendEvent(
          NSEvent.mouseEvent(
            with: .rightMouseDown, location: CGPoint(x: start, y: y), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: overlay.panel.windowNumber, context: nil, eventNumber: 2, clickCount: 1,
            pressure: 1)!)
        try? await Task.sleep(for: .milliseconds(220))
        NotificationCenter.default.removeObserver(probe)
        NSLog("Context items %@", probe.titles.description)
        precondition(probe.titles.count >= 4, "Missing context menu")
        print("Context menu OK", probe.titles)
        // The simulated cursor does not move the system pointer.
        model.open()
        // The previous synthetic menu click was near the grid edge, outside short details.
        overlay.track(CGPoint(x: f.midX, y: f.maxY - model.layout.cardTop(model.style) - 24))
        model.widgets = base
        model.timers.items = []
        model.timers.schedule()
        model.selected = .ai
        model.feed.latest = nil
        await snapshot(view, "ActivityEmpty")
        let emptyHeight = model.size.height
        precondition(emptyHeight == model.layout.contentInset(model.style) + 136)
        model.feed.latest = Activity(
          source: .codex, status: .running, task: "Проверка интерфейса", project: "HALO",
          seconds: 42)
        await snapshot(view, "ActivityRunning")
        precondition(model.size.height > emptyHeight)
        model.feed.latest = nil
        for widget in model.widgets.active {
          model.selected = widget
          try? await Task.sleep(for: .milliseconds(widget == .monitor ? 3300 : 650))
          view.layoutSubtreeIfNeeded()
          precondition(overlay.panel.isVisible && model.engine.mode == .expanded)
          if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let file = URL(filePath: FileManager.default.currentDirectoryPath).appending(
              path: "build/\(widget.id).png")
            try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
          }
          print("Rendered", widget.id)
        }
        model.close()
        NSApp.terminate(nil)
      }
    }
  }
#endif
