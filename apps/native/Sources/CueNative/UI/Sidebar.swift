import SwiftUI

struct Sidebar: View {
  @Bindable var app: AppModel
  @State private var search = ""
  @FocusState private var searching: Bool

  private var meetings: [Meeting] { search.isEmpty ? app.library.meetings : app.library.meetings.filter { $0.matches(search) } }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Spacer()
        IconButton("Settings", "gearshape") { app.openSettings(.general) }
        IconButton("New note", "square.and.pencil") { _ = app.library.add() }.keyboardShortcut("n")
      }
      .panelHeader()

      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.mutedForeground)
        TextField(text: $search, prompt: Text("Search meetings…").foregroundStyle(Color.mutedForeground)) { EmptyView() }.textFieldStyle(.plain).font(
          .ui
        )
        .focused($searching)
        if !search.isEmpty {
          Button("Clear", systemImage: "xmark") { search = "" }.labelStyle(.iconOnly).buttonStyle(.bare).foregroundStyle(Color.mutedForeground).font(
            .system(size: 10))
        }
      }
      .padding(.horizontal, 10).frame(height: 32)
      .background(Color.card, in: .rect(cornerRadius: Radius.md)).outline(searching ? .foreground : .border, Radius.md).motion(
        .hover, value: searching
      )
      .padding(.horizontal, 8).padding(.bottom, 6)

      if let next = app.next, search.isEmpty { NextMeeting(event: next) { app.open(next) }.padding(.horizontal, 8).padding(.top, 4) }

      ScrollView {
        LazyVStack(alignment: .leading, spacing: 1) {
          ForEach(Library.grouped(meetings), id: \.label) { group in
            Text(group.label).font(.labelMedium).foregroundStyle(Color.mutedForeground).padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 4)
            ForEach(group.meetings) { meeting in
              Row(meeting: meeting, selected: app.library.selected?.id == meeting.id, live: app.isRecording(meeting)) {
                app.library.selected = meeting
              }
              .contextMenu {
                Button("Show in Finder") { NSWorkspace.shared.open(meeting.folder) }
                Button("Move to Trash", role: .destructive) { app.delete(meeting) }.disabled(app.isRecording(meeting))
              }
            }
          }
          if meetings.isEmpty {
            Text(search.isEmpty ? "No meetings yet." : "Nothing found.").font(.ui).foregroundStyle(Color.mutedForeground).padding(10)
          }
        }
        .padding(.horizontal, 8).padding(.bottom, 12)
      }
      if let undoable = app.undoable {
        HStack {
          Text(undoable.text).font(.ui).foregroundStyle(Color.mutedForeground)
          Spacer()
          Button("Undo") { app.undo() }.buttonStyle(.cue(.ghost)).keyboardShortcut("z", modifiers: [.command, .option])
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(height: 44).hairline(.top).transition(.opacity)
      }
    }
    .motion(.enter, value: app.undoable?.id)
  }

  /// What the calendar has next.
  private struct NextMeeting: View {
    let event: Event
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
      Button(action: open) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Next, at \(event.start.formatted(date: .omitted, time: .shortened))").font(.captionMedium).foregroundStyle(Color.mutedForeground)
          Text(event.title).font(.uiMedium).foregroundStyle(Color.foreground).lineLimit(1)
          if !event.people.isEmpty {
            Text(event.people.formatted(.list(type: .and))).font(.caption_).foregroundStyle(Color.mutedForeground).lineLimit(1)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 8)
        .background(hovering ? Color.popover : .card, in: .rect(cornerRadius: Radius.md)).outline(.border, Radius.md).contentShape(.rect)
      }
      .buttonStyle(.bare).onHover { hovering = $0 }.help("Prepare for it")
    }
  }

  private struct Row: View {
    let meeting: Meeting
    let selected: Bool
    let live: Bool
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
      Button(action: open) {
        VStack(alignment: .leading, spacing: 2) {
          Text(meeting.title.isEmpty ? "Untitled" : meeting.title).font(selected ? .uiMedium : .ui)
            .foregroundStyle(meeting.title.isEmpty ? Color.mutedForeground : .foreground).lineLimit(1)
          HStack(spacing: 6) {
            if live { LiveDot(pulses: true) }
            Text(live ? "Recording" : subtitle).font(.caption_).foregroundStyle(Color.mutedForeground).monospacedDigit()
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 6)
        .sidebarRow(selected: selected, hovering: hovering)
      }
      .buttonStyle(.bare).onHover { hovering = $0 }.hoverCard { MeetingCard(meeting: meeting, live: live) }
    }

    private var subtitle: String {
      let day = Calendar.current.dateComponents([.day], from: meeting.date, to: .now).day ?? 0
      let when = meeting.date.formatted(day < 7 ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute())
      return [when, meeting.length].compactMap(\.self).joined(separator: " · ")
    }
  }
}
