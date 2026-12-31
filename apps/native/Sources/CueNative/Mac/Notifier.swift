import UserNotifications

/// Says when a meeting's summary is ready, if the user is busy elsewhere.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
  private let open: @MainActor (_ meeting: String) -> Void

  init(open: @escaping @MainActor (String) -> Void) {
    self.open = open
    super.init()
    UNUserNotificationCenter.current().delegate = self
  }

  func ask() async throws -> Bool { try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }

  func summaryReady(_ meeting: String, title: String) {
    let content = UNMutableNotificationContent()
    content.title = title.isEmpty ? "Your summary is ready" : title
    content.body = title.isEmpty ? "Click to read it." : "The summary is ready."
    content.userInfo = ["meeting": meeting]
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: meeting, content: content, trigger: nil)) { error in
      if let error { NSLog("notification: \(error.localizedDescription)") }
    }
  }

  func userNotificationCenter(_: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    if let meeting = response.notification.request.content.userInfo["meeting"] as? String { await open(meeting) }
  }
}
