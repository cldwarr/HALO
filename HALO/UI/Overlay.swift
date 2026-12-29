import SwiftUI

final class IslandPanel: NSPanel {
  weak var model: Model?
  private var horizontal: CGFloat = 0
  private var switched = false
  override func sendEvent(_ event: NSEvent) {
    if event.type == .scrollWheel, event.momentumPhase.isEmpty, let model,
      model.selected == nil, !model.movingCard,
      (model.engine.mode == .expanded && model.widgets.spaces.count > 1)
        || ((model.engine.mode == .hover || model.engine.mode == .compact)
          && model.activities.count > 1)
    {
      if event.phase.contains(.began) {
        horizontal = 0
        switched = false
      }
      if !event.phase.isEmpty, abs(event.scrollingDeltaX) > 1.5 * abs(event.scrollingDeltaY) {
        horizontal += event.scrollingDeltaX
        if !switched && abs(horizontal) > 52 {
          switched = true
          if model.engine.mode == .expanded {
            model.widgets.select(model.widgets.page + (horizontal < 0 ? 1 : -1))
          } else {
            model.cycle(horizontal < 0 ? 1 : -1)
          }
        }
        return
      }
    }
    if event.type == .scrollWheel, event.momentumPhase.isEmpty, let model,
      model.engine.mode == .expanded, let track = model.playback.track, track.volume >= 0,
      abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX)
    {
      let cards = model.widgets.cards
      let plan = model.cardPlan
      let y = frame.height - event.locationInWindow.y - model.layout.cardTop(model.style)
      let x = event.locationInWindow.x - frame.width / 2
      let overPlayer =
        model.selected == .music
        ? abs(x) <= model.size.width / 2 - 16 && y >= 0
          && y <= model.size.height - model.layout.cardTop(model.style) - 16
        : model.selected == nil && plan.height == plan.visibleHeight && cards.contains(.music)
          && plan.index(at: CGPoint(x: x + plan.width / 2, y: y)) == cards.firstIndex(of: .music)
      if overPlayer {
        let delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.22 : 3)
        model.playback.adjustVolume(event.isDirectionInvertedFromDevice ? -delta : delta)
        return
      }
    }
    if event.type == .rightMouseDown
      || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)),
      let model, model.engine.mode == .expanded, model.selected == nil, let contentView
    {
      let cards = model.widgets.cards
      let plan = model.cardPlan
      let location = event.locationInWindow
      let local = CGPoint(
        x: location.x - (frame.width - plan.width) / 2,
        y: frame.height - location.y - model.layout.cardTop(model.style))
      // Let SwiftUI handle scrolled cards in their own coordinate space.
      if plan.visibleHeight == plan.height, let index = plan.index(at: local) {
        let language = UserDefaults.standard.string(forKey: "language") ?? ""
        let menu = NSHostingMenu(
          rootView: CardMenu(model: model, widget: cards[index]).environment(
            \.locale, language.isEmpty ? Locale.autoupdatingCurrent : Locale(identifier: language)))
        NSMenu.popUpContextMenu(menu, with: event, for: contentView)
        return
      }
    }
    super.sendEvent(event)
  }
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}
@MainActor final class Overlay: NSObject {
  let model: Model
  let panel = IslandPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  var monitors: [Any] = []
  var inside = false
  private var frame = CGRect.zero

  private var screens = Set(NSScreen.screens.map(\.number))
  @objc private func screensChanged() {
    let now = Set(NSScreen.screens.map(\.number))
    if let id = now.subtracting(screens).first,
      let name = NSScreen.screens.first(where: { $0.number == id })?.localizedName
    {
      model.notify(.monitor, name, 2, symbol: "display")
    }
    screens = now
  }
  private func brightness(_ event: NSEvent) {
    guard event.subtype.rawValue == 8, (event.data1 >> 8) & 255 == 10 else { return }
    let code = event.data1 >> 16
    guard code == 2 || code == 3 else { return }
    model.notify(
      .monitor, localized(code == 2 ? "Brightness up" : "Brightness down"), 2,
      symbol: code == 2 ? "sun.max.fill" : "sun.min.fill")
  }
  private var lastPoint = CGPoint.zero
  private var wasExpanded = false
  private var passage: HoverPassage?
  private var outsideClickMonitors: [Any] = []
  private var trackedSize = CGSize.zero
  private var lastBounds = CGRect.zero
  private var lastShape: Silhouette?
  private var contour = Path()
  private var interactive = false
  @objc private func activated(_ note: Notification) {
    guard !model.movingCard, !model.engine.dragging,
      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      let key = app.bundleIdentifier, let id = model.widgets.bindings?[key],
      let index = model.widgets.spaces.firstIndex(where: { $0.id == id }),
      index != model.widgets.page
    else { return }
    model.widgets.select(index)
  }
  init(_ model: Model) {
    self.model = model
    super.init()
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(activated(_:)),
      name: NSWorkspace.didActivateApplicationNotification, object: nil)
    panel.model = model
    panel.delegate = self
    panel.registerForDraggedTypes([.fileURL])
    panel.becomesKeyOnlyIfNeeded = true
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.level = .init(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    panel.ignoresMouseEvents = true
    panel.acceptsMouseMovedEvents = true
    panel.contentView = NSHostingView(rootView: Island(model: model))
    for name in [
      NSApplication.didChangeScreenParametersNotification, UserDefaults.didChangeNotification,
    ] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(refresh), name: name, object: nil)
    }
    for name in [
      NSWorkspace.didWakeNotification, NSWorkspace.activeSpaceDidChangeNotification,
    ] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(refresh), name: name, object: nil)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(menuOpened), name: NSMenu.didBeginTrackingNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(menuClosed), name: NSMenu.didEndTrackingNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(screensChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: .systemDefined, handler: { [weak self] in self?.brightness($0) })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: .systemDefined,
      handler: { [weak self] in
        self?.brightness($0)
        return $0
      })
    {
      monitors.append(m)
    }
    let mask: NSEvent.EventTypeMask = [
      .mouseMoved, .leftMouseDragged, .leftMouseUp,
    ]
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: mask, handler: { [weak self] _ in self?.pointer() })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] e in
        self?.pointer()
        return e
      })
    {
      monitors.append(m)
    }
    model.dragFinished = { [weak self] in self?.pointer() }
    refresh()
    observeBounds()
  }
  // Release click interception even when the island shrinks under a stationary cursor.
  private func observeBounds() {
    let old = trackedSize
    let previouslyExpanded = wasExpanded
    withObservationTracking {
      trackedSize = model.size
      wasExpanded = model.engine.mode == .expanded
      _ = model.outline
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self else { return }
        let recheck = self.interactive || self.passage != nil
        self.observeBounds()
        if recheck {
          self.track(self.lastPoint)
        }
      }
    }
    if !wasExpanded || old != trackedSize {
      endPassage()
      if wasExpanded, previouslyExpanded, interactive, inside, !model.movingCard {
        let local = CGPoint(x: lastPoint.x - frame.midX, y: frame.maxY - lastPoint.y)
        passage = HoverPassage(from: old, to: trackedSize, at: local)
      }
    }
  }

  private func observeOutsideClick() {
    guard outsideClickMonitors.isEmpty else { return }
    let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: mask,
      handler: { [weak self] _ in
        self?.outsideClick()
      })
    {
      outsideClickMonitors.append(global)
    }
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] event in
        self?.outsideClick()
        return event
      })
    {
      outsideClickMonitors.append(local)
    }
  }
  private func endPassage() {
    passage = nil
    for monitor in outsideClickMonitors { NSEvent.removeMonitor(monitor) }
    outsideClickMonitors.removeAll()
  }
  func outsideClick() {
    guard passage != nil else { return }
    endPassage()
    track(lastPoint)
  }
  @objc private func menuOpened() { model.menuDepth += 1 }
  @objc private func menuClosed() {
    model.menuDepth = max(0, model.menuDepth - 1)
    pointer()
  }
  @objc func wake() {
    model.timers.schedule()
    model.history.trim()
    if model.widgets.active.contains(.power) { model.hardware.readPower() }
  }
  @objc func refresh() {
    let d = UserDefaults.standard
    model.updateCompact()
    guard
      let screen = NSScreen.screens.first(where: { $0.number == d.integer(forKey: "display") })
        ?? NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
    else { return }
    let f = screen.frame
    let layout = DisplayLayout(
      frame: f, inset: screen.safeAreaInsets.top, left: screen.auxiliaryTopLeftArea,
      right: screen.auxiliaryTopRightArea, offset: d.double(forKey: "offset"),
      menuHeight: f.maxY - screen.visibleFrame.maxY)
    if layout != model.layout { model.layout = layout }
    let scale = d.object(forKey: "scale") as? Double ?? 1
    let corner = d.object(forKey: "corner") as? Double ?? DisplayLayout.bridgeRadius
    if model.scale != scale { model.scale = scale }
    if model.corner != corner { model.corner = corner }
    let hidden =
      d.bool(forKey: "fullscreen") && screen.visibleFrame.maxY == f.maxY && !model.engine.dragging
    if hidden != model.engine.hidden { model.engine.hidden = hidden }
    let previousFrame = frame
    frame = layout.panelFrame(on: f, visibleTop: screen.visibleFrame.maxY)
    if frame != previousFrame { endPassage() }
    if panel.frame != frame { panel.setFrame(frame, display: true) }
    if model.engine.hidden {
      panel.orderOut(nil)
    } else if !panel.isVisible {
      panel.orderFrontRegardless()
    }
    pointer()
  }
  func pointer() {
    #if DEBUG
      // Smoke tests supply their own pointer positions via track(_:).
      if CommandLine.arguments.contains("--smoke") { return }
    #endif
    track(NSEvent.mouseLocation)
  }
  func track(_ p: CGPoint) {
    let y = frame.maxY - p.y
    let x = p.x - frame.midX
    let near =
      !model.engine.hidden && y >= 0 && y <= model.layout.cameraHeight + 30
      && abs(x) <= model.layout.width / 2 + 18
    if near != model.approaching { model.approaching = near }
    if !inside && !interactive && (y < 0 || y > frame.height || abs(x) > frame.width / 2) { return }
    lastPoint = p
    let s = trackedSize
    let bounds = CGRect(x: -s.width / 2 - 8, y: 0, width: s.width + 16, height: s.height)
    let overCamera = y >= 0 && y < model.layout.cameraHeight && abs(x) <= model.layout.width / 2
    let protectedBar = model.style == .bridge && y < model.layout.cameraHeight
    var hit = false
    if !model.engine.hidden && !protectedBar && !overCamera && bounds.contains(CGPoint(x: x, y: y))
    {
      let shape = model.outline
      if lastBounds != bounds || lastShape != shape {
        lastBounds = bounds
        lastShape = shape
        contour = shape.path(in: bounds)
      }
      hit = contour.contains(CGPoint(x: x, y: y))
    }
    if near && !model.movingCard && NSEvent.pressedMouseButtons & 1 != 0
      && model.widgets.active.contains(.shelf)
      && NSPasteboard(name: .drag).types?.contains(.fileURL) == true
    {
      hit = true
    }
    var crossingGap = false
    if wasExpanded && !hit && y >= s.height - 8
      && y <= s.height + DisplayLayout.controlsGap + DisplayLayout.controlsHeight
    {
      let point = CGPoint(x: x, y: y)
      for leading in [false, true] where !leading || model.selected == nil {
        let rect = DisplayLayout.controlFrame(panel: s, leading: leading)
        guard x >= rect.minX && x <= rect.maxX else { continue }
        let radius = rect.height / 2
        let dx = max(0, abs(point.x - rect.midX) - (rect.width / 2 - radius))
        hit = hypot(dx, point.y - rect.midY) <= radius
        // Keep hover through the gap without stealing clicks from applications below.
        crossingGap = y <= rect.midY
        break
      }
    }
    if interactive != hit && !model.movingCard {
      interactive = hit
      panel.ignoresMouseEvents = !hit
    }
    var active = hit || crossingGap || (overCamera && !model.engine.hidden)
    if passage != nil {
      if !active, !protectedBar, model.engine.mode == .expanded,
        passage?.allows(CGPoint(x: x, y: y)) == true
      {
        active = true
        observeOutsideClick()
      } else {
        endPassage()
      }
    }
    if active != inside {
      inside = active
      model.hover(active)
    }
  }
}

// A window-level destination stays registered even when the idle bridge has an empty path.
extension Overlay: NSWindowDelegate, NSDraggingDestination {
  func acceptsFiles(at point: CGPoint) -> Bool {
    guard !model.engine.hidden, model.widgets.active.contains(.shelf),
      !model.movingCard
    else { return false }
    let y = frame.height - point.y
    let x = point.x - frame.width / 2
    if y >= 0 && y <= model.layout.cameraHeight + 28 && abs(x) <= model.layout.width / 2 {
      return true
    }
    guard model.engine.expanded || model.engine.dragging || model.engine.compact else {
      return false
    }
    let size = model.size
    let rect = CGRect(x: -size.width / 2 - 8, y: 0, width: size.width + 16, height: size.height)
    return model.outline.path(in: rect).contains(CGPoint(x: x, y: y))
  }

  func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

  func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard
      sender.draggingSource as? NSView == nil
        || (sender.draggingSource as? NSView)?.window !== panel,
      sender.draggingPasteboard.types?.contains(.fileURL) == true,
      acceptsFiles(at: sender.draggingLocation)
    else {
      endFileDrag()
      return []
    }
    if !model.engine.dragging {
      model.open()
      model.selected = .shelf
      model.engine.dragging = true
    }
    return .copy
  }

  func draggingExited(_ sender: (any NSDraggingInfo)?) { endFileDrag() }
  func draggingEnded(_ sender: any NSDraggingInfo) { endFileDrag() }

  private func endFileDrag() {
    guard model.engine.dragging else { return }
    model.engine.dragging = false
    pointer()
    if !model.engine.hovering { model.hover(false) }
  }

  func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    defer { endFileDrag() }
    return importFiles(from: sender.draggingPasteboard, at: sender.draggingLocation)
  }

  func importFiles(from board: NSPasteboard, at point: CGPoint) -> Bool {
    guard acceptsFiles(at: point),
      let files = board.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
      !files.isEmpty
    else { return false }
    model.shelf.add(files)
    model.open()
    model.selected = .shelf
    return true
  }
}
