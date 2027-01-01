import SwiftUI

struct MainView: View {
  let app: AppModel
  @AppStorage(Column.sidebar.key) private var sidebarWidth = Column.sidebar.standard
  @AppStorage(Column.coach.key) private var coachWidth = Column.coach.standard

  var body: some View {
    GeometryReader { window in
      let coach = app.showsCoach && app.tabs.current.meeting != nil
      let sidebarSpace = window.size.width - Column.middle - (coach ? Column.coach.limits.lowerBound : 0)
      let sidebar = Column.sidebar.fitting(sidebarWidth, in: sidebarSpace)
      HStack(spacing: 0) {
        Sidebar(app: app).panel().frame(width: sidebar)
        ColumnEdge(.sidebar, shown: sidebar, space: sidebarSpace)
        VStack(spacing: 0) {
          if app.tabs.several { TabBar(app: app) }
          ZStack {
            // All that were looked at stay, so nothing typed or scrolled is lost.
            ForEach(app.tabs.all.filter { $0.seen > 0 }) { tab in
              let front = tab === app.tabs.current
              page(tab, front: front, coachSpace: window.size.width - Column.middle - sidebar)
                .opacity(front ? 1 : 0).disabled(!front).accessibilityHidden(!front).zIndex(front ? 1 : 0)
            }
          }
        }
      }
    }
    .background(Color.background).ignoresSafeArea().tint(Color.foreground)
  }

  @ViewBuilder private func page(_ tab: Tab, front: Bool, coachSpace: Double) -> some View {
    switch tab.page {
    case .blank: NewTab(app: app, front: front)
    case .settings(let page): SettingsView(app: app, page: page)
    case .meeting(let meeting):
      HStack(spacing: 0) {
        MeetingView(app: app, tab: tab, meeting: meeting, front: front)
        if app.showsCoach {
          let width = Column.coach.fitting(coachWidth, in: coachSpace)
          ColumnEdge(.coach, trailing: true, shown: width, space: coachSpace)
          CoachView(app: app, meeting: meeting, live: app.isRecording(meeting)).panel().frame(width: width).transition(.opacity)
        }
      }
      .id(meeting.id).motion(.enter, value: app.showsCoach)
    }
  }
}
