import CoreSpotlight

/// Meetings in the Mac's own search. The index stays on this Mac.
enum Spotlight {
  @MainActor static func add(_ meetings: [Meeting]) {
    let items = meetings.map { meeting in
      let about = CSSearchableItemAttributeSet(contentType: .text)
      about.title = meeting.title.isEmpty ? "Untitled meeting" : meeting.title
      about.contentDescription = meeting.summary
      about.textContent = "\(meeting.notes)\n\(meeting.summary)"
      about.contentCreationDate = meeting.date
      let item = CSSearchableItem(uniqueIdentifier: meeting.id, domainIdentifier: "meetings", attributeSet: about)
      item.expirationDate = .distantFuture
      return item
    }
    CSSearchableIndex.default().indexSearchableItems(items, completionHandler: report)
  }

  static func remove(_ meeting: String) { CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: [meeting], completionHandler: report) }

  static func removeAll() { CSSearchableIndex.default().deleteAllSearchableItems(completionHandler: report) }

  /// The meeting the user picked in Spotlight.
  static func meeting(in activity: NSUserActivity) -> String? {
    activity.activityType == CSSearchableItemActionType ? activity.userInfo?[CSSearchableItemActivityIdentifier] as? String : nil
  }

  private static func report(_ error: Error?) {
    if let error { Log.error("Spotlight didn't take a change", error) }
  }
}
