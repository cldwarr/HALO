import Foundation

struct AccessoryCharge: Equatable, Sendable {
  let left: Int?
  let right: Int?
  let caseLevel: Int?
  let device: Int?
  var listening: Int? { [left, right].compactMap { $0 }.min() ?? device }

  // Accept only reported percentages for the current route. Never infer case charge.
  static func read(_ data: Data, name: String) -> Self? {
    guard !name.isEmpty, data.count < 4_000_000,
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let sections = root["SPBluetoothDataType"] as? [[String: Any]]
    else { return nil }
    for section in sections {
      guard let devices = section["device_connected"] as? [[String: Any]] else { continue }
      for entry in devices {
        guard let values = entry[name] as? [String: Any] else { continue }
        func percentage(_ key: String) -> Int? {
          guard let raw = values["device_batteryLevel" + key] as? String,
            let result = Int(raw.trimmingCharacters(in: CharacterSet(charactersIn: "% \n"))),
            (0...100).contains(result)
          else { return nil }
          return result
        }
        let charge = Self(
          left: percentage("Left"), right: percentage("Right"),
          caseLevel: percentage("Case"), device: percentage("Main") ?? percentage(""))
        if charge.listening != nil || charge.caseLevel != nil { return charge }
      }
    }
    return nil
  }
}
