import CoreGraphics
import Foundation
import Testing

@testable import HaloCore

@Test func registry() throws {
  var widgets = WidgetManager()
  #expect(!widgets.active.contains(.clipboard))
  widgets.enable(.music, false)
  widgets.enable(.music, true)
  let restored = try JSONDecoder().decode(WidgetManager.self, from: JSONEncoder().encode(widgets))
  #expect(restored.active == widgets.active)
  #expect(Set(restored.order).count == Widget.allCases.count)
}
@Test func priority() {
  var e = Engine()
  e.compact = true
  e.push(.init(source: .power, text: "A", priority: 1))
  e.push(.init(source: .timer, text: "B", priority: 3))
  e.push(.init(source: .power, text: "C", priority: 2))
  #expect(e.queue.map(\.text) == ["B", "C"])
  #expect(e.mode == .notification)
  e.dragging = true
  e.hidden = true
  #expect(e.mode == .dragging)
  e.dragging = false
  #expect(e.mode == .hidden)
  e.hidden = false
  e.queue.removeAll()
  #expect(e.mode == .compact)
}
@Test func geometry() {
  let f = CGRect(x: -1600, y: 0, width: 1600, height: 900)
  let d = DisplayLayout(
    frame: f, inset: 32, left: CGRect(x: -1600, y: 868, width: 700, height: 32),
    right: CGRect(x: -700, y: 868, width: 700, height: 32), offset: 1)
  #expect(d.width == 200 && d.center == -800 && d.top == 32)
  let external = DisplayLayout(frame: f, inset: 0, left: nil, right: nil, offset: 0)
  #expect(external.center == f.midX)
  #expect(external.size(.expanded, scale: 1).width > external.width)
}
@Test func countdownAcrossSleep() {
  let now = Date()
  var t = Countdown(60, now: now)
  t.toggle(now.addingTimeInterval(10))
  #expect(t.remaining(now.addingTimeInterval(500)) == 50)
  t.toggle(now.addingTimeInterval(501))
  #expect(t.remaining(now.addingTimeInterval(560)) == 0)
  t.reset(now)
  #expect(t.remaining(now) == 60)
}
@Test func activityValidation() {
  let valid = #"{"source":"codex","status":"waiting","task":"Build","project":"HALO"}"#
  #expect(Activity.parse(Data(valid.utf8))?.status == .waiting)
  #expect(Activity.parse(Data(valid.replacingOccurrences(of: "task", with: "prompt").utf8)) == nil)
  #expect(Activity.parse(Data(repeating: 1, count: 2049)) == nil)
}
@Test func historyWraps() {
  var ring = Ring<Int>(3)
  for i in 0...6 { ring.add(i) }
  #expect(ring.ordered == [4, 5, 6])
}
@Test func rapidHover() {
  var e = Engine()
  e.hovering = true
  e.hovering = false
  e.completeHover(true)
  #expect(e.mode == .idle)
  e.hovering = true
  e.completeHover(true)
  e.push(.init(source: .power, text: "AC", priority: 2))
  e.compact = true
  #expect(e.mode == .expanded)
  e.dragging = true
  e.hovering = false
  e.completeHover(false)
  #expect(e.expanded)
}
@Test func resolutionChange() {
  let a = DisplayLayout(
    frame: CGRect(x: 0, y: 0, width: 1440, height: 900), inset: 30, left: nil, right: nil, offset: 0
  )
  let b = DisplayLayout(
    frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), inset: 0, left: nil, right: nil, offset: 1
  )
  #expect(!a.physical && a.top >= 30)
  #expect(b.center > a.center && b.center + 290 < 1920)
}
@Test func keepsMenuBarFree() {
  let screen = CGRect(x: -1512, y: 200, width: 1512, height: 982)
  let d = DisplayLayout(
    frame: screen, inset: 32, left: .init(x: -1512, y: 1150, width: 666, height: 32),
    right: .init(x: -666, y: 1150, width: 666, height: 32), offset: 0)
  #expect(d.panelFrame(on: screen, visibleTop: 1150).maxY == screen.maxY)
  #expect(d.size(.compact, scale: 1).width == d.width + 68)
  #expect(d.size(.compact, scale: 1, style: .bridge).width == d.width)
  #expect(d.contentInset(.bridge) > d.top)
  #expect(d.size(.idle, scale: 1).height == d.top)
  for style in NotchStyle.allCases {
    let row = d.size(.expanded, scale: 1, style: style, grid: .row)
    let square = d.size(.expanded, scale: 1, style: style, grid: .square)
    #expect(row.height < square.height && row.width > square.width)
    #expect(square.height < DisplayLayout.canvasHeight)
  }
  let external = DisplayLayout(frame: screen, inset: 0, left: nil, right: nil, offset: 0)
  #expect(external.panelFrame(on: screen, visibleTop: 1158).maxY == 1158)
}
@Test func dashboardMigrationAndOrdering() throws {
  let old = #"{"order":["Music","Timers","System","Clipboard"],"disabled":["Clipboard"]}"#
  var w = try JSONDecoder().decode(WidgetManager.self, from: Data(old.utf8))
  #expect(w.cards == [.music, .timer, .monitor])
  w.pin(.timer, false)
  #expect(w.active.contains(.timer))
  w.pin(.clipboard, true)
  w.order.reverse()
  #expect(w.cards == [.clipboard, .monitor, .music])
  w.enable(.monitor, false)
  let decoded = try JSONDecoder().decode(WidgetManager.self, from: JSONEncoder().encode(w))
  #expect(decoded.cards == [.clipboard, .music])
}
@Test func adaptiveCards() {
  for count in 0...Widget.allCases.count {
    for grid in GridStyle.allCases {
      for scale in [0.94, 1.0, 1.16] {
        let plan = CardLayout(count: count, grid: grid, scale: scale, available: 1048)
        #expect(plan.frames.count == count)
        #expect(plan.width <= 1048 && plan.visibleHeight <= 316)
        #expect(plan.visibleHeight == min(316, plan.height))
        if count <= 10 { #expect(plan.height <= 316) }
        for (i, f) in plan.frames.enumerated() {
          #expect(f.minX >= 0 && f.maxX <= plan.width && f.maxY <= plan.height)
          #expect(plan.index(at: CGPoint(x: f.midX, y: f.midY)) == i)
          #expect(!plan.frames.prefix(i).contains(where: { $0.intersects(f) }))
        }
      }
    }
  }
  let widths = (1...5).map { CardLayout(count: $0, grid: .row, scale: 1, available: 1048).width }
  #expect(Set(widths).count == 5)
}
@Test func editCards() throws {
  var w = WidgetManager()
  let initial = w.cards
  w.swapCards(.music, .timer)
  #expect(w.cards.first == .timer)
  w.replaceCard(.music, with: .clipboard)
  #expect(w.cards == [.timer, .audio, .clipboard, .monitor])
  #expect(w.active.contains(.music))
  w.swapCards(.music, .clipboard)
  #expect(w.cards.count == initial.count)
  let data = try JSONEncoder().encode(w)
  #expect(try JSONDecoder().decode(WidgetManager.self, from: data).cards == w.cards)
}

@Test func narrowDisplayWrapsCards() {
  let plan = CardLayout(count: 10, grid: .row, scale: 1, available: 568)
  #expect(plan.height > plan.visibleHeight)
  #expect(
    plan.visibleHeight + DisplayLayout.cardInset + DisplayLayout.cardInset
      + DisplayLayout.controlsGap + DisplayLayout.controlsHeight <= DisplayLayout.canvasHeight)
  #expect(plan.index(at: CGPoint(x: 10, y: plan.height - 10)) == 8)
  #expect(plan.index(at: CGPoint(x: 10, y: plan.height + 20)) == nil)
}

@Test func detailContentAndFooter() {
  let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
  let d = DisplayLayout(
    frame: screen, inset: 32, left: .init(x: 0, y: 868, width: 630, height: 32),
    right: .init(x: 810, y: 868, width: 630, height: 32), offset: 0)
  for style in NotchStyle.allCases {
    for detail in DetailHeight.allCases {
      let size = d.size(.expanded, scale: 1, style: style, detail: detail)
      #expect(size.height == d.contentInset(style) + CGFloat(detail.rawValue) + 72)
      #expect(size.width == 544)
    }
    #expect(
      d.size(.dragging, scale: 1, style: style, detail: .status)
        == d.size(.expanded, scale: 1, style: style, detail: .full))
  }
}

@Test func hoverAcrossResize() throws {
  let large = CGSize(width: 800, height: 400)
  let small = CGSize(width: 544, height: 200)
  for sign: CGFloat in [-1, 1] {
    let origin = CGPoint(x: sign * 370, y: 300)
    var path = try #require(HoverPassage(from: large, to: small, at: origin))
    let samples = [
      origin, CGPoint(x: sign * 310, y: 270), CGPoint(x: sign * 312, y: 275), origin,
      CGPoint(x: 0, y: 420),
    ]
    let held = samples.map { path.allows($0) }
    #expect(held == [true, true, true, false, false])
    #expect(HoverPassage(from: small, to: large, at: .zero) == nil)
  }
}

@Test func dashboardMargins() {
  let d = DisplayLayout(
    frame: CGRect(x: 0, y: 0, width: 1440, height: 900), inset: 33,
    left: .init(x: 0, y: 867, width: 630, height: 33),
    right: .init(x: 810, y: 867, width: 630, height: 33), offset: 0)
  for style in NotchStyle.allCases {
    for count in [1, 4, 7, 10] {
      let grid = d.cards(count, grid: .square, scale: 1)
      let panel = d.size(.expanded, scale: 1, style: style, count: count)
      let side = (panel.width - grid.width) / 2
      #expect(side == 16)
      #expect(d.cardTop(style) - d.contentInset(style) == side)
      #expect(panel.height - d.cardTop(style) - grid.visibleHeight == 16)
    }
  }
}

@Test func controlIslands() throws {
  let panel = CGSize(width: 544, height: 283)
  let left = DisplayLayout.controlFrame(panel: panel, leading: true)
  let right = DisplayLayout.controlFrame(panel: panel, leading: false)
  #expect(left.minX == -right.maxX)
  #expect(left.minY == panel.height + 8)
  #expect(left.midY == right.midY)
  #expect(left.maxX < right.minX)
  let start = CGPoint(x: left.midX, y: left.midY)
  var path = try #require(HoverPassage(from: panel, to: CGSize(width: 864, height: 175), at: start))
  let allowed = [start, CGPoint(x: start.x, y: start.y - 40)].map { path.allows($0) }
  #expect(allowed == [true, true])
}

@Test func insertionPreviewAndPersistence() throws {
  var w = WidgetManager()
  let original = w.order
  let preview = w.insertionOrder(.music, at: 3)
  #expect(w.order == original)
  #expect(preview == [.audio, .timer, .monitor, .music])
  w.moveCard(.music, to: 3)
  #expect(w.cards == preview)
  #expect(w.order.firstIndex(of: .calendar) == original.firstIndex(of: .calendar))
  w.moveCard(.music, to: 0)
  #expect(w.order == original)
}

@Test func customSizes() throws {
  var w = WidgetManager()
  w.resize(.music, .large)
  w.resize(.audio, .small)
  let migrated = try JSONDecoder().decode(WidgetManager.self, from: JSONEncoder().encode(w))
  #expect(migrated.cardSizes == [.large, .small, .medium, .medium])
  #expect(CardSize.medium.resized(by: -42) == .small)
  #expect(CardSize.medium.resized(by: 55) == .large)
  for n in 1...10 {
    for width: CGFloat in [360, 568, 1048] {
      let sizes = (0..<n).map { CardSize.allCases[$0 % 3] }
      let layout = CardLayout(count: n, grid: .square, scale: 1, available: width, sizes: sizes)
      #expect(layout.width <= width)
      for (i, cell) in layout.frames.enumerated() {
        #expect(cell.width >= 196 && cell.maxX <= layout.width)
        #expect(layout.index(at: CGPoint(x: cell.midX, y: cell.midY)) == i)
      }
    }
  }
}

@Test func realChargeOnly() {
  let data = Data(
    #"{"SPBluetoothDataType":[{"device_connected":[{"AirPods":{"device_batteryLevelLeft":"67%","device_batteryLevelRight":"42 %","device_batteryLevelCase":"199%"}}]}]}"#
      .utf8)
  let result = AccessoryCharge.read(data, name: "AirPods")
  #expect(result?.listening == 42)
  #expect(result?.left == 67)
  #expect(result?.caseLevel == nil)
  #expect(AccessoryCharge.read(data, name: "Other") == nil)
}

@Test func pageRoundTrip() throws {
  var w = WidgetManager()
  w.prepare("Main")
  w.resize(.timer, .large)
  w.setTitle(.music, visible: false)
  let initial = w.cards
  w.create("Work", cards: [.notes, .clipboard, .timer])
  #expect(w.cards == [.notes, .timer])
  #expect(w.disabled.contains(.clipboard))
  #expect(w.size(.timer) == .medium && w.hiddenTitles.isEmpty)
  w.bindings = ["test": w.spaces[1].id]
  w = try JSONDecoder().decode(WidgetManager.self, from: JSONEncoder().encode(w))
  w.select(0)
  #expect(w.cards == initial && w.hiddenTitles.contains(.music) && w.size(.timer) == .large)
  w.select(1)
  w.deleteCurrent()
  #expect(w.cards == initial && w.bindings?.isEmpty == true)
  w.create("Next", cards: [.network])
  w.select(0)
  w.deleteCurrent()
  #expect(w.page == 0 && w.cards == [.network])
}
@Test func arithmetic() {
  #expect(Calculation.solve(" -2,5 × (3+1) / 2 ") == -5)
  #expect(Calculation.solve("1+2*3") == 7)
  for invalid in ["()", "1/0", "1 2", "(3", "3x", "--1", String(repeating: "(", count: 300)] {
    #expect(Calculation.solve(invalid) == nil)
  }
}

@Test func mixedHeightCards() {
  for n in 1...32 {
    for width: CGFloat in [318, 640, 986] {
      let layout = CardLayout(
        count: n, grid: .row, scale: 1, available: width, tall: (0..<n).map { $0 % 3 == 0 })
      for (index, rect) in layout.frames.enumerated() {
        #expect(rect.height == (index % 3 == 0 ? 208 : 100))
        #expect(rect.maxX <= width && rect.maxY <= layout.height)
        #expect(!layout.frames.prefix(index).contains { $0.intersects(rect) })
      }
    }
  }
}

@Test func layoutImport() throws {
  var manager = WidgetManager()
  manager.create("Layout", cards: [.music, .shelf, .timer])
  manager.tall = [.music]
  let data = try manager.exportPage()
  let disabled = manager.disabled
  try manager.importPage(data)
  #expect(manager.tall == [.music])
  #expect(manager.disabled == disabled)
  #expect(throws: (any Error).self) { try manager.importPage(Data(repeating: 1, count: 32769)) }
}

@Test func buildEvent() {
  let payload =
    #"{"source":"xcode","status":"running","task":"Build","project":"HALO","percent":72}"#
  #expect(Activity.parse(Data(payload.utf8))?.percent == 72)
  #expect(Activity.parse(Data(payload.replacingOccurrences(of: "72", with: "101").utf8)) == nil)
}
