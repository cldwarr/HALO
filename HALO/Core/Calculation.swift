import Foundation

struct Calculation {
  private var input: Substring
  static func solve(_ text: String) -> Double? {
    guard text.utf8.count <= 256 else { return nil }
    var parser = Self(input: Substring(text.replacingOccurrences(of: ",", with: ".")))
    guard let result = parser.expression(), parser.input.isEmpty, result.isFinite else {
      return nil
    }
    return result
  }
  private mutating func take(_ char: Character) -> Bool {
    input = input.drop(while: { $0.isWhitespace })
    guard input.first == char else { return false }
    input.removeFirst()
    return true
  }
  private mutating func expression() -> Double? {
    guard var value = term() else { return nil }
    while true {
      if take("+") {
        guard let rhs = term() else { return nil }
        value += rhs
      } else if take("-") {
        guard let rhs = term() else { return nil }
        value -= rhs
      } else {
        return value
      }
    }
  }
  private mutating func term() -> Double? {
    guard var value = number() else { return nil }
    while true {
      if take("*") || take("×") {
        guard let rhs = number() else { return nil }
        value *= rhs
      } else if take("/") || take("÷") {
        guard let rhs = number(), rhs != 0 else { return nil }
        value /= rhs
      } else {
        return value
      }
    }
  }
  private mutating func number() -> Double? {
    let sign = take("-") ? -1.0 : 1.0
    if take("(") {
      guard let value = expression(), take(")") else { return nil }
      return sign * value
    }
    let digits = input.prefix { $0.isNumber || $0 == "." }
    guard let n = Double(digits) else { return nil }
    input = input.dropFirst(digits.count)
    return sign * n
  }
}
