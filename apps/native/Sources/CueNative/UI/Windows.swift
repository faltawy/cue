import SwiftUI

struct MainView: View {
  let app: AppModel
  var tab: MeetingView.Tab?
  @AppStorage(Column.sidebar.key) private var sidebarWidth = Column.sidebar.standard
  @AppStorage(Column.coach.key) private var coachWidth = Column.coach.standard

  var body: some View {
    ZStack {
      // Kept underneath, so nothing typed or scrolled is lost.
      meetings.opacity(app.settingsPage == nil ? 1 : 0).disabled(app.settingsPage != nil)
      if let page = app.settingsPage { SettingsView(app: app, page: page) }
    }
    .background(Color.background).ignoresSafeArea().tint(Color.foreground)
  }

  private var meetings: some View {
    GeometryReader { window in
      let coach = app.showsCoach && app.library.selected != nil
      let sidebarSpace = window.size.width - Column.middle - (coach ? Column.coach.limits.lowerBound : 0)
      let sidebar = Column.sidebar.fitting(sidebarWidth, in: sidebarSpace)
      let coachSpace = window.size.width - Column.middle - sidebar
      HStack(spacing: 0) {
        Sidebar(app: app).panel().frame(width: sidebar)
        ColumnEdge(.sidebar, shown: sidebar, space: sidebarSpace)
        if let meeting = app.library.selected {
          MeetingView(app: app, meeting: meeting, tab: tab).id(meeting.id)
          if coach {
            let width = Column.coach.fitting(coachWidth, in: coachSpace)
            ColumnEdge(.coach, trailing: true, shown: width, space: coachSpace)
            CoachView(app: app, meeting: meeting, live: app.isRecording(meeting)).id(meeting.id).panel().frame(width: width).transition(.opacity)
          }
        } else {
          VStack(spacing: 12) {
            EmptyState(title: "No meetings yet", text: "Press Record when a call begins.").frame(height: 100)
            RecordButton(app: app)
            if let notice = app.notice { Notice(text: notice).fixedSize() }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .motion(.enter, value: app.showsCoach)
    }
  }
}
