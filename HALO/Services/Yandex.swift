import AppKit
import ApplicationServices

struct YandexPlayer: PlayerAdapter {
  let id = "ru.yandex.desktop.music"
  let divisor = 1.0
  let artwork = ""
}

// Only inspect labelled transport controls in the selected player's window.
// No global key events, keystroke logging or foreground application switches.
actor YandexBridge {
  private func attribute<T>(_ node: AXUIElement, _ key: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else {
      return nil
    }
    return value as? T
  }

  func read(pid: pid_t, command: String) -> Track? {
    guard AXIsProcessTrusted() else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.25)
    guard let windows: [AXUIElement] = attribute(app, "AXWindows"), let window = windows.first
    else { return nil }
    let title: String = attribute(window, "AXTitle") ?? ""
    var stack = [window]
    var buttons: [String: AXUIElement] = [:]
    var volume: AXUIElement?
    var position: AXUIElement?
    var playing = false
    let start = ContinuousClock.now
    for _ in 0..<420 {
      guard !Task.isCancelled, start.duration(to: .now) < .milliseconds(650),
        let node = stack.popLast()
      else { break }
      let role: String = attribute(node, "AXRole") ?? ""
      if role == "AXButton" || role == "AXSlider" {
        let description: String = attribute(node, "AXDescription") ?? ""
        let label: String = description.isEmpty ? (attribute(node, "AXTitle") ?? "") : description
        let key = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if role == "AXSlider" {
          if key.contains("громк") || key.contains("volume") { volume = node }
          if ["позиция", "прогресс", "перемотка", "position", "seek", "progress"].contains(
            where: key.contains)
          {
            position = node
          }
        } else {
          switch key {
          case "пауза", "приостановить", "pause":
            playing = true
            buttons["playpause"] = node
          case "играть", "воспроизвести", "продолжить", "play", "resume":
            if !playing { buttons["playpause"] = node }
          case "следующий трек", "следующий", "next", "next track": buttons["next track"] = node
          case "предыдущий трек", "предыдущий", "previous", "previous track":
            buttons["previous track"] = node
          default: break
          }
        }
      } else if ![
        "AXTextField", "AXTextArea", "AXSecureTextField", "AXLink", "AXStaticText", "AXImage",
        "AXList", "AXTable",
      ].contains(role),
        let children: [AXUIElement] = attribute(node, "AXChildren")
      {
        stack.append(contentsOf: children.suffix(100))
      }
      if buttons.count == 3 && volume != nil && position != nil { break }
    }
    guard !Task.isCancelled, buttons.count == 3 else { return nil }
    func slider(_ node: AXUIElement?) -> (Double, Double)? {
      guard let node, let value: NSNumber = attribute(node, "AXValue"),
        let max: NSNumber = attribute(node, "AXMaxValue"), max.doubleValue > 0
      else { return nil }
      var settable = DarwinBoolean(false)
      guard AXUIElementIsAttributeSettable(node, "AXValue" as CFString, &settable) == .success,
        settable.boolValue
      else { return nil }
      return (value.doubleValue, max.doubleValue)
    }
    let level = slider(volume)
    let time = slider(position)
    if let button = buttons[command] {
      guard AXUIElementPerformAction(button, "AXPress" as CFString) == .success else { return nil }
      if command == "playpause" { playing.toggle() }
    } else if let value = command.split(separator: " ").last.flatMap({ Double($0) }) {
      if command.hasPrefix("set sound volume"), let volume, let level {
        AXUIElementSetAttributeValue(
          volume, "AXValue" as CFString, NSNumber(value: value * level.1 / 100))
      } else if command.hasPrefix("set player position"), let position, let time, time.1 > 1 {
        AXUIElementSetAttributeValue(position, "AXValue" as CFString, NSNumber(value: value))
      }
    }
    let name = title.isEmpty ? "Яндекс Музыка" : title
    let positionInfo = time.flatMap { $0.1 > 1 ? $0 : nil }
    return Track(
      title: name, artist: "", playing: playing, duration: positionInfo?.1 ?? 0,
      position: positionInfo?.0 ?? 0, volume: level.map { 100 * $0.0 / $0.1 } ?? -1)
  }
}
