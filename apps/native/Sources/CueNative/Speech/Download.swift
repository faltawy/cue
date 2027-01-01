import CryptoKit
import Foundation

enum Download {
  /// Fetches a file into a temporary place. It has to match its checksum.
  static func file(_ url: URL, checksum: String) async throws -> URL {
    let (file, response) = try await URLSession.shared.download(from: url)
    do {
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CueError("the download was refused") }
      guard SHA256.hash(data: try Data(contentsOf: file)).map({ String(format: "%02x", $0) }).joined() == checksum else {
        throw CueError("the file arrived damaged")
      }
    } catch {
      try? FileManager.default.removeItem(at: file)
      throw error
    }
    return file
  }
}
