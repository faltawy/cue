import Foundation
import Testing

@testable import CueNative

private func folder() throws -> URL {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).resolvingSymlinksInPath()
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}

private func write(_ text: String, to place: URL) throws {
  try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
  try text.write(to: place, atomically: true, encoding: .utf8)
}

@Test func theProjectsSkillWinsOverTheUsersOwn() throws {
  let (home, project) = (try folder(), try folder())
  try write("---\nname: brief\ndescription: Mine\n---\nHome.", to: home.appending(path: ".claude/skills/brief/SKILL.md"))
  try write("---\ndescription: >\n  Prices,\n  in words.\n---\nPrices.", to: home.appending(path: ".agents/skills/prices/SKILL.md"))
  try write("---\ndescription: \"The project's\"\n---\nProject.", to: project.appending(path: ".claude/skills/brief/SKILL.md"))
  #expect(Skill.all(in: nil, home: home).map(\.about) == ["Mine", "Prices, in words."])
  let skills = Skill.all(in: project, home: home)
  #expect(skills.map(\.name) == ["brief", "prices"] && skills[0].about == "The project's")
  #expect(try skills[0].instructions.hasSuffix("Project."))
}

@Test @MainActor func aSlashOrAnAtSignOnlyCountsAtTheStartOfAWord() {
  func query(_ draft: String) -> String? { Composer.query(in: draft).map { "\($0.sign)\($0.words)" } }
  #expect(query("/") == "/" && query("use /bri") == "/bri" && query("راجع @تصميم") == "@تصميم")
  #expect(query("20/30") == nil && query("sara@example.com") == nil && query("/brief and") == nil)
}

@Test func onlySkillFoldersAreReadableOutsideTheProject() throws {
  let home = try folder()
  let skill = home.appending(path: "skills/brief")
  try write("x", to: skill.appending(path: "notes.md"))
  try write("x", to: home.appending(path: "secret.txt"))
  try FileManager.default.createSymbolicLink(at: skill.appending(path: "link.txt"), withDestinationURL: home.appending(path: "secret.txt"))
  let toolbox = Toolbox(skills: [skill])
  #expect(toolbox.mayRead(skill.appending(path: "notes.md").path))
  #expect(!toolbox.mayRead(skill.path + "/../../secret.txt") && !toolbox.mayRead(skill.appending(path: "link.txt").path))
  #expect(!toolbox.mayRead(skill.path + "-other/notes.md") && !toolbox.mayRead(skill.appending(path: ".env").path))
}

@Test @MainActor func aMeetingsOwnFolderWinsAndIsRemembered() throws {
  let (standard, own) = (try folder(), try folder())
  let name = "cue-test-\(UUID().uuidString)"
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let settings = Settings(store: store)
  settings.folder = standard
  let root = try folder()
  let meeting = Library(root: root).add(title: "Plan")
  #expect(settings.folder(for: meeting.project)?.path == standard.path)
  meeting.project = .folder(own)
  meeting.save()
  let again = try #require(Library(root: root).meetings.first)
  #expect(settings.folder(for: again.project)?.path == own.path)
  #expect(settings.folder(for: .nothing) == nil)
  try FileManager.default.removeItem(at: own)
  #expect(settings.folder(for: again.project) == nil)
}

@Test @MainActor func aDeletedMeetingCanBePutBack() throws {
  let library = Library(root: try folder())
  let meeting = library.add(title: "Plan")
  meeting.notes = "Not lost."
  let trash = try #require(try library.delete(meeting))
  #expect(library.meetings.isEmpty && !FileManager.default.fileExists(atPath: meeting.folder.path))
  try library.restore(meeting, from: trash)
  #expect(library.meetings.first === meeting)
  #expect(Library(root: library.root).meetings.first?.notes == "Not lost.")
}
