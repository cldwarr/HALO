import SwiftUI

@Observable @MainActor final class Timers {
  var items: [Countdown] = []
  var changed: (() -> Void)?
  var done: (() -> Void)?
  var alarm: Task<Void, Never>?
  var nearest: Date? { items.compactMap(\.deadline).min() }
  func schedule() {
    alarm?.cancel()
    let now = Date()
    for i in items.indices.reversed() where items[i].remaining(now) <= 0 {
      if items[i].pomodoro {
        if !items[i].resting && !CommandLine.arguments.contains("--smoke") {
          let d = UserDefaults.standard
          let current =
            Calendar.current.isDateInToday(
              Date(timeIntervalSince1970: d.double(forKey: "focusDay")))
            ? d.integer(forKey: "focusToday") : 0
          d.set(current + 1, forKey: "focusToday")
          d.set(now.timeIntervalSince1970, forKey: "focusDay")
          d.set(d.integer(forKey: "focusCount") + 1, forKey: "focusCount")
        }
        items[i].resting.toggle()
        items[i].reset(now)
      } else {
        items.remove(at: i)
      }
      done?()
    }
    changed?()
    guard let nearest else { return }
    alarm = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(max(0, nearest.timeIntervalSinceNow))) } catch {
        return
      }
      self?.schedule()
    }
  }
  func start(_ minutes: Int, focus: Bool = false) {
    items.append(Countdown(Double(minutes) * 60, pomodoro: focus))
    schedule()
  }
}
struct TimerView: View {
  let timers: Timers
  @State private var minutes = 10
  var body: some View {
    VStack {
      HStack {
        ForEach([1, 5, 15], id: \.self) { m in Button("\(m) min") { timers.start(m) } }
        Button("Pomodoro") { timers.start(25, focus: true) }
        Spacer()
        Stepper("\(minutes) min", value: $minutes, in: 1...720)
        Button {
          timers.start(minutes)
        } label: {
          Image(systemName: "plus")
        }.accessibilityLabel("Start timer")
      }
      Divider()
      ScrollView {
        LazyVStack {
          ForEach(timers.items) { t in
            HStack {
              Image(systemName: t.pomodoro ? (t.resting ? "cup.and.saucer" : "brain") : "timer")
                .foregroundStyle(.orange)
              if let end = t.deadline {
                Text(timerInterval: Date.distantPast...end, countsDown: true)
              } else {
                Text(clock(t.paused))
              }
              Spacer()
              Button {
                edit(t) { $0.toggle(.now) }
              } label: {
                Image(systemName: t.deadline == nil ? "play.fill" : "pause.fill")
              }.accessibilityLabel("Play or pause")
              Button {
                edit(t) { $0.reset(.now) }
              } label: {
                Image(systemName: "arrow.counterclockwise")
              }.accessibilityLabel("Reset")
              Button {
                timers.items.removeAll { $0.id == t.id }
                timers.schedule()
              } label: {
                Image(systemName: "xmark")
              }.accessibilityLabel("Remove")
            }.font(.system(.title3, design: .monospaced)).buttonStyle(.borderless).padding(8)
          }
        }
      }.overlay {
        if timers.items.isEmpty { Text("Choose a duration").foregroundStyle(.secondary) }
      }
    }
  }
  func edit(_ t: Countdown, _ body: (inout Countdown) -> Void) {
    if let i = timers.items.firstIndex(where: { $0.id == t.id }) {
      body(&timers.items[i])
      timers.schedule()
    }
  }
}
