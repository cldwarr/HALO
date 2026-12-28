import Foundation

struct Countdown: Identifiable, Equatable {
  let id = UUID()
  let duration: Double
  var deadline: Date?
  var paused: Double
  var pomodoro: Bool
  var resting = false
  init(_ seconds: Double, now: Date = .now, pomodoro: Bool = false) {
    duration = seconds
    deadline = now.addingTimeInterval(seconds)
    paused = seconds
    self.pomodoro = pomodoro
  }
  func remaining(_ now: Date) -> Double { max(0, deadline?.timeIntervalSince(now) ?? paused) }
  mutating func toggle(_ now: Date) {
    if deadline == nil {
      deadline = now.addingTimeInterval(paused)
    } else {
      paused = remaining(now)
      deadline = nil
    }
  }
  mutating func reset(_ now: Date) { deadline = now.addingTimeInterval(resting ? 300 : duration) }
}
