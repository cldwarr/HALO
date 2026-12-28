import SwiftUI

struct MusicCard: View {
  let playback: Playback
  var body: some View {
    if let track = playback.track {
      HStack(spacing: 8) {
        Artwork(playback: playback).frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 10))
        VStack(alignment: .leading, spacing: 2) {
          Text(track.title).font(.body.weight(.medium)).lineLimit(1)
          Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
          HStack(spacing: 12) {
            PlayingBars(playing: track.playing)
            Button {
              playback.send("previous track")
            } label: {
              Image(systemName: "backward.fill")
            }.accessibilityLabel("Previous")
            Button {
              playback.send("playpause")
            } label: {
              Image(systemName: track.playing ? "pause.fill" : "play.fill")
            }.accessibilityLabel("Play or pause")
            Button {
              playback.send("next track")
            } label: {
              Image(systemName: "forward.fill")
            }.accessibilityLabel("Next")
          }.frame(height: 20)
        }
      }
    } else {
      VStack(alignment: .leading, spacing: 8) {
        Text(playback.unavailable ? "Start playback" : "Choose a player").foregroundStyle(
          .secondary)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 4) {
            ForEach(Player.allCases, id: \.self) { p in
              Button(p == .yandex ? "Яндекс" : p.rawValue) {
                UserDefaults.standard.set(p.rawValue, forKey: "player")
                playback.select(p)
              }.font(.caption.weight(.medium)).buttonStyle(.bordered).controlSize(.small)
            }
          }.fixedSize()
          Menu("Player") {
            ForEach(Player.allCases, id: \.self) { p in
              Button(p.rawValue) {
                UserDefaults.standard.set(p.rawValue, forKey: "player")
                playback.select(p)
              }
            }
          }
        }
      }
    }
  }
}

struct TimerCard: View {
  let timers: Timers
  var body: some View {
    if let timer = timers.items.first(where: { $0.deadline == timers.nearest })
      ?? timers.items.first
    {
      HStack {
        Group {
          if let end = timer.deadline {
            Text(timerInterval: Date.distantPast...end, countsDown: true)
          } else {
            Text(clock(timer.paused))
          }
        }.font(.system(size: 24, weight: .medium, design: .rounded)).monospacedDigit()
          .minimumScaleFactor(0.65).lineLimit(1)
        Spacer(minLength: 2)
        Button {
          if let index = timers.items.firstIndex(where: { $0.id == timer.id }) {
            timers.items[index].toggle(.now)
            timers.schedule()
          }
        } label: {
          Image(systemName: timer.deadline == nil ? "play.fill" : "pause.fill")
            .foregroundStyle(.orange).frame(width: 32, height: 32).background(
              .orange.opacity(0.17), in: Circle())
        }.accessibilityLabel("Play or pause")
        Button {
          timers.items.removeAll { $0.id == timer.id }
          timers.schedule()
        } label: {
          Image(systemName: "stop.fill").frame(width: 32, height: 32).background(
            .white.opacity(0.11), in: Circle())
        }.accessibilityLabel("Remove")
      }
    } else {
      HStack(spacing: 8) {
        ForEach([1, 5, 15, 25], id: \.self) { minutes in
          Button {
            timers.start(minutes, focus: minutes == 25)
          } label: {
            Text("\(minutes)").monospacedDigit().font(.body.weight(.medium)).frame(
              maxWidth: .infinity, minHeight: 32
            ).background(.white.opacity(0.08), in: .rect(cornerRadius: 8)).foregroundStyle(
              PanelInk.label)
          }.help(minutes == 25 ? Text("Pomodoro") : Text("\(minutes) min"))
        }
      }
    }
  }
}

struct ShelfCard: View {
  let shelf: Shelf
  var body: some View {
    if shelf.items.isEmpty {
      Text("Drop files here").font(.callout).foregroundStyle(
        .secondary
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .overlay {
        RoundedRectangle(cornerRadius: 10).stroke(
          .white.opacity(0.14), style: .init(lineWidth: 1, dash: [4, 4]))
      }
    } else {
      ScrollView(.horizontal) {
        LazyHStack(spacing: 8) {
          ForEach(shelf.items) { item in
            Button {
              shelf.show(item.url)
            } label: {
              VStack(spacing: 2) {
                Thumbnail(item: item, side: 32)
                Text(item.url.lastPathComponent).font(.caption2).lineLimit(1).truncationMode(
                  .middle
                ).frame(width: 56)
              }
            }.onDrag { NSItemProvider(object: item.url as NSURL) }
          }
        }
      }.scrollIndicators(.hidden)
    }
  }
}

struct ClipboardCard: View {
  let history: History
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if history.denied {
        Text("Allow clipboard access in System Settings").foregroundStyle(.secondary).lineLimit(2)
      } else if history.items.isEmpty {
        Text("New copies appear here automatically").foregroundStyle(.secondary).lineLimit(2)
      } else {
        ForEach(history.items.prefix(2)) { clip in
          Button {
            history.copy(clip)
          } label: {
            HStack {
              ClipIcon(clip:clip)
              Text(clip.label).lineLimit(1)
              Spacer(minLength: 2)
              Image(systemName: "doc.on.doc").font(.caption).foregroundStyle(.secondary)
            }.contentShape(Rectangle())
          }.help("Copy")
        }
      }
    }
  }
}

struct PowerCard: View {
  let battery: Battery
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        Text("\(battery.percent)%").font(.title2.weight(.semibold)).monospacedDigit()
        Spacer()
        if battery.minutes > 0 {
          Text(String(format: "%d:%02d", battery.minutes / 60, battery.minutes % 60))
            .monospacedDigit().foregroundStyle(.secondary)
        }
        if battery.plugged { Image(systemName: "bolt.fill").foregroundStyle(.green) }
      }
      GeometryReader { geo in
        Capsule().fill(.white.opacity(0.11)).overlay(alignment: .leading) {
          Capsule().fill(battery.percent <= 20 && !battery.plugged ? Color.orange : .green)
            .frame(width: geo.size.width * Double(battery.percent) / 100)
        }
      }.frame(height: 4)
    }
  }
}
