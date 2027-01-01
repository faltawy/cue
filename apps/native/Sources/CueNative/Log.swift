import OSLog

/// What went wrong, in macOS's own log. People are asked to send it with a problem, so it never has the words of an error:
/// they can name a file, or repeat what a service answered.
enum Log {
  private static let logger = Logger(subsystem: "com.faltawy.cue-native", category: "app")

  static func error(_ what: StaticString, _ error: any Error) {
    logger.error("\(String(describing: what), privacy: .public): \(kind(of: error), privacy: .public)")
  }

  static func kind(of error: any Error) -> String {
    switch error {
    case let error as CueError: return "CueError at \(error.place)"
    case DecodingError.keyNotFound(let key, let context): return "DecodingError: no \(path(context.codingPath + [key]))"
    case DecodingError.valueNotFound(_, let context): return "DecodingError: nothing in \(path(context.codingPath))"
    case DecodingError.typeMismatch(let type, let context): return "DecodingError: \(path(context.codingPath)) isn't a \(type)"
    case DecodingError.dataCorrupted(let context): return "DecodingError: can't read \(path(context.codingPath))"
    default:
      let error = error as NSError
      return ([error] + error.underlyingErrors.map { $0 as NSError }).map { "\($0.domain) \($0.code)" }.joined(separator: " < ")
    }
  }

  private static func path(_ keys: [any CodingKey]) -> String {
    keys.isEmpty ? "the file" : keys.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
  }
}
