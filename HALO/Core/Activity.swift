import Foundation

struct Activity: Codable, Equatable, Sendable {
  enum Source: String, Codable { case claude, codex, opencode, ollama, xcode, tests, capture }
  enum Status: String, Codable { case running, waiting, completed, failed }
  let source: Source
  let status: Status
  let task: String
  let project: String
  let seconds: Int?
  var percent: Int? = nil
  static func parse(_ data: Data) -> Activity? {
    guard data.count <= 2048,
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      Set(object.keys).isSubset(of: ["source", "status", "task", "project", "seconds", "percent"]),
      let event = try? JSONDecoder().decode(Self.self, from: data),
      (0...100).contains(event.percent ?? 0), (0...31_536_000).contains(event.seconds ?? 0),
      [event.task, event.project].allSatisfy({
        (1...96).contains($0.count) && $0.rangeOfCharacter(from: .controlCharacters) == nil
      })
    else { return nil }
    return event
  }
}
struct Ring<Element> {
  private var data: [Element] = []
  private var head = 0
  let capacity: Int
  init(_ capacity: Int) { self.capacity = max(1, capacity) }
  mutating func add(_ value: Element) {
    if data.count < capacity {
      data.append(value)
    } else {
      data[head] = value
      head = (head + 1) % capacity
    }
  }
  var ordered: [Element] { Array(data[head...] + data[..<head]) }
}
