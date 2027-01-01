import SwiftUI

/// A tab with nothing in it yet: what is next, and the meetings to open.
struct NewTab: View {
  let app: AppModel
  let front: Bool
  @State private var search = ""
  @State private var highlighted = 0
  @FocusState private var typing: Bool

  private var found: [Meeting] {
    Array((search.isEmpty ? app.library.meetings : app.library.meetings.filter { $0.matches(search) }).prefix(7))
  }

  var body: some View {
    let found = found
    if app.library.meetings.isEmpty {
      VStack(spacing: 12) {
        EmptyState(title: "No meetings yet", text: "Press Record when a call begins.").frame(height: 100)
        if !app.tabs.several { RecordButton(app: app) }
        if let notice = app.notice { Notice(text: notice) { app.notice = nil }.fixedSize() }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 0) {
        if !app.tabs.several {
          HStack {
            Spacer()
            RecordButton(app: app)
          }
          .padding(.horizontal, 16).frame(height: 52)
        }
        ScrollView {
          VStack(alignment: .leading, spacing: 1) {
            if let notice = app.notice { Notice(text: notice) { app.notice = nil }.padding(.bottom, 12) }
            SearchField(prompt: "Find a meeting…", height: 40, text: $search, focus: $typing)
              .onSubmit { if found.indices.contains(highlighted) { app.open(found[highlighted]) } }
              .onKeyPress(.downArrow) { step(1) }.onKeyPress(.upArrow) { step(-1) }
            if let next = app.next, search.isEmpty { NextMeeting(event: next) { app.open(next) }.padding(.top, 12) }
            Text(found.isEmpty ? "Nothing found." : search.isEmpty ? "Recent" : "Meetings").font(.labelMedium).foregroundStyle(Color.mutedForeground)
              .padding(.horizontal, 10).padding(.top, 16).padding(.bottom, 4)
            ForEach(Array(found.enumerated()), id: \.element.id) { place, meeting in
              MeetingRow(meeting: meeting, selected: typing && place == highlighted, live: app.isRecording(meeting)) { app.open(meeting) }
            }
          }
          .frame(maxWidth: 440).padding(.horizontal, 24).padding(.top, 72).padding(.bottom, 24).frame(maxWidth: .infinity)
        }
      }
      .onChange(of: search) { highlighted = 0 }
      .onChange(of: front, initial: true) { if front { typing = true } }
    }
  }

  private func step(_ by: Int) -> KeyPress.Result {
    highlighted = min(max(highlighted + by, 0), max(found.count - 1, 0))
    return .handled
  }
}
