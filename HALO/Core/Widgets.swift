import Foundation

enum Widget: String, CaseIterable, Identifiable, Codable {
  case music = "Music"
  case power = "Battery"
  case audio = "Headphones"
  case shelf = "Files"
  case timer = "Timers"
  case calendar = "Calendar"
  case clipboard = "Clipboard"
  case monitor = "System"
  case ai = "AI Activity"
  case actions = "Actions"
  case weather = "Weather"
  case notes = "Notes"
  case network = "Network"
  case calculator = "Calculator"
  case eyedropper = "Eyedropper"
  case links = "Links"
  case world = "World clock"
  case reminders = "Reminders"
  case bluetooth = "Bluetooth"
  case wifi = "Wi-Fi"
  case disk = "Storage"
  case github = "GitHub"
  case currency = "Exchange rates"
  case recorder = "Voice recorder"
  case screenshots = "Screenshots"
  case qr = "QR code"
  case awake = "Stay awake"
  case focus = "Focus stats"
  case translate = "Translate"
  case speedTest = "Speed test"
  case developer = "Developer"
  case downloads = "Downloads"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .music: "music.note"
    case .power: "battery.75percent"
    case .audio: "headphones"
    case .shelf: "tray"
    case .timer: "timer"
    case .calendar: "calendar"
    case .clipboard: "clipboard"
    case .monitor: "waveform.path.ecg"
    case .ai: "terminal"
    case .weather: "cloud.sun"
    case .notes: "note.text"
    case .network: "arrow.up.arrow.down"
    case .calculator: "plus.forwardslash.minus"
    case .eyedropper: "eyedropper"
    case .links: "link"
    case .world: "globe"
    case .reminders: "checklist"
    case .bluetooth: "antenna.radiowaves.left.and.right"
    case .wifi: "wifi"
    case .disk: "internaldrive"
    case .github: "chevron.left.forwardslash.chevron.right"
    case .currency: "banknote"
    case .recorder: "waveform"
    case .screenshots: "camera.viewfinder"
    case .qr: "qrcode"
    case .awake: "cup.and.saucer"
    case .focus: "chart.bar"
    case .translate: "bubble.left.and.text.bubble.right"
    case .speedTest: "speedometer"
    case .developer: "hammer"
    case .downloads: "arrow.down.circle"
    case .actions: "bolt"
    }
  }
}
struct WidgetManager: Codable {
  var tall: Set<Widget>?
  var pages: [Workspace]?
  var current: Int?
  var bindings: [String: UUID]?
  var order = Widget.allCases
  var disabled: Set<Widget> = [
    .calendar, .clipboard, .ai, .weather, .notes, .network, .calculator, .eyedropper, .links,
    .world, .reminders, .bluetooth, .wifi, .disk, .github, .currency, .recorder, .screenshots, .qr,
    .awake, .focus, .translate, .speedTest, .developer, .downloads,
  ]
  // Optional for decoding 0.1 preferences without resetting the existing order.
  var pinned: Set<Widget>?
  var sizes: [String: CardSize]?
  private var titlesOff: Set<Widget>?
  var hiddenTitles: Set<Widget> { titlesOff ?? [] }
  mutating func setTitle(_ widget: Widget, visible: Bool) {
    var copy = hiddenTitles
    if visible { copy.remove(widget) } else { copy.insert(widget) }
    titlesOff = copy.isEmpty ? nil : copy
  }
  var cards: [Widget] {
    active.filter { (pinned ?? [.music, .monitor, .audio, .timer]).contains($0) }
  }
  mutating func pin(_ widget: Widget, _ value: Bool) {
    var chosen = pinned ?? Set(cards)
    if value {
      chosen.insert(widget)
      disabled.remove(widget)
    } else {
      chosen.remove(widget)
    }
    pinned = chosen
  }
  var active: [Widget] { order.filter { !disabled.contains($0) } }
  mutating func enable(_ widget: Widget, _ value: Bool) {
    if value { disabled.remove(widget) } else { disabled.insert(widget) }
  }
}

extension WidgetManager {
  // Moving pinned cards must not reorder disabled modules or unpinned entries.
  mutating func swapCards(_ first: Widget, _ second: Widget) {
    guard first != second, cards.contains(first), cards.contains(second),
      let a = order.firstIndex(of: first), let b = order.firstIndex(of: second)
    else { return }
    order.swapAt(a, b)
  }
  mutating func replaceCard(_ old: Widget, with new: Widget) {
    guard cards.contains(old), !cards.contains(new), let a = order.firstIndex(of: old),
      let b = order.firstIndex(of: new)
    else { return }
    pin(old, false)
    pin(new, true)
    order.swapAt(a, b)
  }
}

extension WidgetManager {
  func insertionOrder(_ widget: Widget, at index: Int) -> [Widget] {
    var result = cards
    guard result.indices.contains(index), let old = result.firstIndex(of: widget) else {
      return result
    }
    result.insert(result.remove(at: old), at: index)
    return result
  }

  mutating func moveCard(_ widget: Widget, to index: Int) {
    let visible = Set(cards)
    var next = insertionOrder(widget, at: index).makeIterator()
    order = order.map { visible.contains($0) ? (next.next() ?? $0) : $0 }
  }
}

enum CardSize: String, Codable, CaseIterable {
  case small = "S"
  case medium = "M"
  case large = "L"
  func resized(by distance: Double) -> Self {
    let steps = Int((distance / 48).rounded())
    let index = Self.allCases.firstIndex(of: self) ?? 1
    return Self.allCases[min(2, max(0, index + steps))]
  }
}
extension WidgetManager {
  func size(_ widget: Widget) -> CardSize { sizes?[widget.id] ?? .medium }
  var cardSizes: [CardSize] { cards.map(size) }
  mutating func resize(_ widget: Widget, _ value: CardSize) {
    var copy = sizes ?? [:]
    copy[widget.id] = value == .medium ? nil : value
    sizes = copy.isEmpty ? nil : copy
  }
}

struct Workspace: Identifiable, Codable {
  var id = UUID()
  var name: String
  var order = Widget.allCases
  var pinned: Set<Widget>?
  var sizes: [String: CardSize]?
  var tall: Set<Widget>?
  var hidden: Set<Widget>?
}
extension WidgetManager {
  func migrated() -> Self {
    var copy = self
    let additions = Widget.allCases.filter { !order.contains($0) }
    copy.order += additions
    copy.disabled.formUnion(additions)
    return copy
  }
  var spaces: [Workspace] { pages ?? [] }
  var page: Int { current ?? 0 }
  mutating func prepare(_ name: String) {
    if spaces.isEmpty {
      pages = [Workspace(name: name)]
      current = 0
    }
  }
  mutating func select(_ index: Int) {
    guard spaces.indices.contains(index), index != page else { return }
    let old = spaces[page]
    let next = spaces[index]
    let i = page
    pages?[i] = Workspace(
      id: old.id, name: old.name, order: order, pinned: pinned, sizes: sizes, tall: tall,
      hidden: titlesOff)
    current = index
    order = next.order + Widget.allCases.filter { !next.order.contains($0) }
    pinned = next.pinned
    tall = next.tall
    sizes = next.sizes
    titlesOff = next.hidden
  }
  mutating func create(_ name: String, cards: [Widget] = []) {
    prepare("HALO")
    pages?.append(
      Workspace(
        name: name, order: cards + Widget.allCases.filter { !cards.contains($0) },
        pinned: Set(cards)))
    select(spaces.count - 1)
    disabled.subtract(cards.filter { ![.clipboard, .calendar, .ai].contains($0) })
  }
  mutating func deleteCurrent() {
    guard spaces.count > 1 else { return }
    let old = page
    let id = spaces[old].id
    select(old == 0 ? 1 : old - 1)
    pages?.remove(at: old)
    bindings = bindings?.filter { $0.value != id }
    if old == 0 { current = 0 }
  }
}

extension WidgetManager {
  var cardHeights: [Bool] { cards.map { tall?.contains($0) == true } }
  func exportPage() throws -> Data {
    let name = spaces.indices.contains(page) ? spaces[page].name : "HALO"
    return try JSONEncoder().encode(
      Workspace(
        name: name, order: order, pinned: Set(cards), sizes: sizes, tall: tall, hidden: hiddenTitles
      ))
  }
  mutating func importPage(_ data: Data) throws {
    guard data.count <= 32768 else { throw CocoaError(.fileReadTooLarge) }
    var copy = try JSONDecoder().decode(Workspace.self, from: data)
    guard copy.name.count <= 64, Set(copy.order).count == copy.order.count, !copy.order.isEmpty
    else { throw CocoaError(.fileReadCorruptFile) }
    prepare("HALO")
    copy.id = UUID()
    pages?.append(copy)
    select(spaces.count - 1)
  }
}
