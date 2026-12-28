import SwiftUI

struct PlayingBars: View {
  let playing: Bool
  @Environment(\.accessibilityReduceMotion) private var systemReduce
  @AppStorage("reduce") private var reduce = false
  @AppStorage("eco") private var eco = false
  var body: some View {
    if playing && !systemReduce && !reduce && !eco {
      TimelineView(.animation(minimumInterval: 1.0 / 24)) { tick in
        bars(tick.date.timeIntervalSinceReferenceDate)
      }.accessibilityHidden(true)
    } else {
      Image(systemName: playing ? "waveform" : "pause.fill").accessibilityHidden(true)
    }
  }
  private func bars(_ time: Double) -> some View {
    HStack(spacing: 2) {
      ForEach(0..<5, id: \.self) { i in
        let wave = sin(time * (3.4 + Double(i) * 0.6) + Double(i))
        Capsule().frame(width: 2, height: 4 + (wave + 1) * (i == 2 ? 6 : 4))
      }
    }.frame(width: 20, height: 18)
  }
}

struct Artwork: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @AppStorage("reduce") private var reduce = false
  @AppStorage("eco") private var eco = false
  let playback: Playback
  var body: some View {
    if let cover = playback.cover {
      ZStack {
        Image(decorative: cover.image, scale: 2).resizable().scaledToFill()
          .id(ObjectIdentifier(cover.image)).transition(.opacity)
      }.animation(
        reduced || reduce || eco ? nil : .easeInOut(duration: 0.28),
        value: ObjectIdentifier(cover.image))
    } else {
      ZStack {
        Color(white: 0.11)
        Image(systemName: "music.note").foregroundStyle(.secondary)
      }
    }
  }
}
struct Music: View {
  let playback: Playback
  @Environment(\.accessibilityReduceMotion) private var systemReduce
  @AppStorage("reduce") private var reduce = false
  @AppStorage("eco") private var eco = false
  @State private var seeking: Double?
  @State private var volume: Double?
  var accent: Color {
    guard let c = playback.cover?.rgb else { return .blue }
    return Color(
      red: 0.28 + Double(c[0]) / 360, green: 0.28 + Double(c[1]) / 360,
      blue: 0.28 + Double(c[2]) / 360)
  }
  var body: some View {
    if let t = playback.track {
      HStack(spacing: 20) {
        Artwork(playback: playback).frame(width: 128, height: 128).clipShape(
          .rect(cornerRadius: 16)
        )
        .id(t.title).transition(.opacity)
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 6) {
            PlayingBars(playing: t.playing)
            Text(playback.player?.rawValue ?? "").font(.caption.weight(.medium))
          }.foregroundStyle(accent)
          Text(t.title).font(.title3.weight(.semibold)).lineLimit(1)
          Text(t.artist).foregroundStyle(.secondary).lineLimit(1)
          if t.duration > 0 {
            TimelineView(.periodic(from: .now, by: t.playing ? 1 : 3600)) { context in
              HStack {
                Text(clock(seeking ?? t.elapsed(context.date)))
                Slider(
                  value: Binding(
                    get: { seeking ?? t.elapsed(context.date) }, set: { seeking = $0 }),
                  in: 0...max(1, t.duration)
                ) {
                  Text("Position")
                } onEditingChanged: { editing in
                  if !editing, let seeking {
                    playback.send("set player position to \(Int(seeking))")
                    self.seeking = nil
                  }
                }.labelsHidden().tint(accent)
                Text(clock(t.duration))
              }.font(.system(.caption, design: .monospaced))
            }
          }
          HStack(spacing: 16) {
            Button {
              playback.send("previous track")
            } label: {
              Image(systemName: "backward.fill")
            }.accessibilityLabel("Previous")
            Button {
              playback.send("playpause")
            } label: {
              Image(systemName: t.playing ? "pause.fill" : "play.fill").font(.title2).frame(
                width: 24)
            }.accessibilityLabel("Play or pause")
            Button {
              playback.send("next track")
            } label: {
              Image(systemName: "forward.fill")
            }.accessibilityLabel("Next")
            Spacer()
            if t.volume >= 0 {
              Image(systemName: "speaker.wave.2.fill").foregroundStyle(.secondary)
              Slider(
                value: Binding(
                  get: { volume ?? playback.pendingVolume ?? t.volume }, set: { volume = $0 }),
                in: 0...100
              ) {
                Text("Volume")
              } onEditingChanged: { editing in
                if !editing, let volume {
                  playback.send("set sound volume to \(Int(volume))")
                  self.volume = nil
                }
              }.labelsHidden().frame(width: 76)
            }
          }.buttonStyle(.plain)
        }
      }.animation(systemReduce || reduce || eco ? nil : .easeOut(duration: 0.16), value: t.title)
    } else {
      VStack(spacing: 12) {
        Image(systemName: "music.note").font(.system(size: 24, weight: .medium))
          .foregroundStyle(.white).frame(width: 48, height: 48).background(
            Color(white: 0.11), in: .rect(cornerRadius: 14))
        if playback.player == .yandex {
          if !AXIsProcessTrusted() {
            Button("Allow Yandex Music control") {
              let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
              _ = AXIsProcessTrustedWithOptions(options)
            }
          } else {
            Button("Open Yandex Music") {
              playback.openYandex()
              playback.refresh()
            }
            Text("Player controls are not available").font(.caption).foregroundStyle(.secondary)
          }
        } else {
          Text(
            playback.unavailable
              ? "Start playback and check Automation access"
              : "Choose a player to allow playback control")
        }
        HStack(spacing: 12) {
          ForEach(Player.allCases, id: \.self) { p in
            Button {
              UserDefaults.standard.set(p.rawValue, forKey: "player")
              playback.select(p)
            } label: {
              Text(p.rawValue).font(.body.weight(.medium)).frame(width: 116, height: 32)
                .background(Color(white: 0.14), in: .rect(cornerRadius: 10))
            }
          }
        }.buttonStyle(.plain)
      }
    }
  }
}
func clock(_ seconds: Double) -> String {
  let value = Int(max(0, seconds))
  return String(format: "%02d:%02d", value / 60, value % 60)
}
