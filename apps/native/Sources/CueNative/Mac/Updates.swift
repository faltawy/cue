import AppKit
import Observation
import Security

/// Finds, checks and installs new versions of Cue from its releases on GitHub.
@MainActor @Observable
final class Updates {
  enum State: Equatable {
    case idle
    case checking
    case downloading(String)
    case ready(String)
    case failed(String)
  }

  struct Release: Decodable {
    struct Asset: Decodable {
      let name: String
      let url: URL
      enum CodingKeys: String, CodingKey {
        case name
        case url = "browser_download_url"
      }
    }
    let tag: String
    let draft: Bool
    let body: String?
    let assets: [Asset]
    enum CodingKeys: String, CodingKey {
      case tag = "tag_name"
      case draft, body, assets
    }

    /// The desktop app's tags have no "native-", and a version still being tried has a "-beta" or the like.
    var version: String? {
      guard !draft, let version = tag.wholeMatch(of: #/native-v(\d+\.\d+\.\d+)/#)?.1 else { return nil }
      return String(version)
    }
    var download: URL? { assets.first { $0.name.hasSuffix(".zip") }?.url }
  }

  static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
  /// Only a released Cue looks for updates by itself; one built on this Mac does when asked.
  static let released = Bundle.main.infoDictionary?["CueUpdates"] as? Bool ?? false
  private static let feed = URL(string: "https://api.github.com/repos/faltawy/cue/releases?per_page=50")!

  private(set) var state = State.idle
  private(set) var checked: Date?
  /// What the new version brings, in Markdown.
  private(set) var notes = ""
  @ObservationIgnored private var app: URL?

  init(state: State = .idle, notes: String = "") { (self.state, self.notes) = (state, notes) }

  var isReady: Bool { if case .ready = state { true } else { false } }
  var busy: Bool {
    switch state {
    case .checking, .downloading: true
    case .idle, .ready, .failed: false
    }
  }

  func check() async {
    switch state {
    case .checking, .downloading, .ready: return
    case .idle, .failed: state = .checking
    }
    do {
      let (data, response) = try await URLSession.shared.data(from: Self.feed)
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CueError("GitHub didn't answer. Try again later.") }
      checked = .now
      guard let new = Self.newest(in: try JSONDecoder().decode([Release].self, from: data), after: Self.version) else {
        state = .idle
        return
      }
      (state, notes) = (.downloading(new.version), new.notes)
      app = try await Self.fetch(new.version, from: new.download)
      state = .ready(new.version)
    } catch {
      NSLog("the update failed: \(error)")
      state = .failed(error.localizedDescription)
    }
  }

  /// Puts the new version, if there is one, in this one's place, to be there the next time Cue is opened.
  func replace() throws {
    guard let app else { return }
    _ = try FileManager.default.replaceItemAt(Bundle.main.bundleURL, withItemAt: app)
    try? FileManager.default.removeItem(at: app.deletingLastPathComponent())
    self.app = nil
  }

  /// Opens the new version once this one has quit.
  func restart() {
    guard case .ready = state else { return }
    do {
      try replace()
      let opener = Process()
      opener.executableURL = URL(filePath: "/bin/sh")
      opener.arguments = [
        "-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec open \"$2\"", "cue", String(ProcessInfo.processInfo.processIdentifier),
        Bundle.main.bundlePath,
      ]
      try opener.run()
      NSApp.terminate(nil)
    } catch {
      NSLog("the update couldn't be installed: \(error)")
      state = .failed("Couldn't replace Cue. Move it to Applications, then try again.")
    }
  }

  nonisolated static func newest(in releases: [Release], after current: String) -> (version: String, download: URL, notes: String)? {
    releases.compactMap { release in release.version.flatMap { version in release.download.map { (version, $0, release.body ?? "") } } }
      .filter { isNewer($0.0, than: current) }.max { isNewer($1.0, than: $0.0) }
  }

  nonisolated static func isNewer(_ version: String, than other: String) -> Bool { version.compare(other, options: .numeric) == .orderedDescending }

  @concurrent private nonisolated static func fetch(_ version: String, from url: URL) async throws -> URL {
    let (file, response) = try await URLSession.shared.download(from: url)
    defer { try? FileManager.default.removeItem(at: file) }
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CueError("The new version couldn't be downloaded.") }
    let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: Bundle.main.bundleURL, create: true)
    do {
      return try unpack(file, version, into: folder)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  private nonisolated static func unpack(_ file: URL, _ version: String, into folder: URL) throws -> URL {
    let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", file.path, folder.path])
    ditto.waitUntilExit()
    let app = folder.appending(path: "Cue Native.app")
    guard ditto.terminationStatus == 0, let bundle = Bundle(url: app) else { throw CueError("The new version couldn't be unpacked.") }
    try verify(app, against: ownRequirement())
    // An older version is signed just as well.
    guard bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version else { throw CueError("The download isn't the new version.") }
    return app
  }

  /// What macOS knows this app by: its name and the certificate that signed it.
  nonisolated static func ownRequirement() throws -> SecRequirement {
    var code: SecCode?
    var file: SecStaticCode?
    var requirement: SecRequirement?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code, SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
      SecCodeCopyDesignatedRequirement(file, [], &requirement) == errSecSuccess, let requirement
    else { throw CueError("Cue couldn't check its own signature.") }
    return requirement
  }

  nonisolated static func verify(_ app: URL, against requirement: SecRequirement) throws {
    var file: SecStaticCode?
    let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
    guard SecStaticCodeCreateWithPath(app as CFURL, [], &file) == errSecSuccess, let file,
      SecStaticCodeCheckValidity(file, flags, requirement) == errSecSuccess
    else { throw CueError("The new version isn't signed by the maker of this one, so it wasn't installed.") }
  }
}
