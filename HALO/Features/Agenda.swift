import EventKit
import SwiftUI

struct Meeting: Identifiable, Sendable {
  let id: String, title: String, date: Date
}
actor AgendaReader {
  private let store = EKEventStore()
  func events() async throws -> [Meeting]? {
    guard try await store.requestFullAccessToEvents() else { return nil }
    let cal = Calendar.current
    let start = cal.startOfDay(for: .now)
    guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return [] }
    let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
    return store.events(matching: predicate).compactMap { e in
      guard let id = e.eventIdentifier else { return nil }
      return Meeting(id: id, title: e.title ?? "", date: e.startDate)
    }.sorted { $0.date < $1.date }
  }
}
@Observable @MainActor final class Agenda {
  var events: [Meeting]?
  private var task: Task<Void, Never>?
  private let reader = AgendaReader()
  func load(_ enabled: Bool) {
    task?.cancel()
    guard enabled else {
      events = nil
      return
    }
    task = Task {
      let result = try? await reader.events()
      if !Task.isCancelled { events = result }
    }
  }
}
struct AgendaView: View {
  let agenda: Agenda
  var body: some View {
    Group {
      if let events = agenda.events {
        if events.isEmpty {
          Text("No events today")
        } else {
          ScrollView {
            LazyVStack {
              ForEach(events) { event in
                Button {
                  var url = URLComponents()
                  url.scheme = "ical"
                  url.host = "ekevent"
                  url.path = "/" + event.id
                  if let link = url.url { NSWorkspace.shared.open(link) }
                } label: {
                  HStack {
                    Text(event.date, style: .time).monospacedDigit().foregroundStyle(PanelInk.label)
                    Text(event.title).lineLimit(1)
                    Spacer()
                    Text(event.date, style: .relative).foregroundStyle(.secondary)
                  }.padding(8)
                }.buttonStyle(.plain)
              }
            }
          }
        }
      } else {
        Text("Allow Calendar access in System Settings")
      }
    }.onAppear { agenda.load(true) }.onReceive(
      NotificationCenter.default.publisher(for: .EKEventStoreChanged)
    ) { _ in agenda.load(true) }
  }
}
