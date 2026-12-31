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
        Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.mutedInk)
        TextField(text: $search, prompt: Text("Search meetings…").foregroundStyle(Color.faintInk)) { EmptyView() }.textFieldStyle(.plain).font(.ui)
          .focused($searching)
        if !search.isEmpty {
          Button("Clear", systemImage: "xmark") { search = "" }.labelStyle(.iconOnly).buttonStyle(.bare).foregroundStyle(Color.mutedInk).font(
            .system(size: 10))
        }
      }
      .padding(.horizontal, 10).frame(height: 32)
      .background(Color.card, in: .rect(cornerRadius: Radius.field)).outline(searching ? .ink : .line, Radius.field).motion(.hover, value: searching)
      .padding(.horizontal, 8).padding(.bottom, 6)

      if let next = app.next, search.isEmpty { NextMeeting(event: next) { app.open(next) }.padding(.horizontal, 8).padding(.top, 4) }

      ScrollView {
        LazyVStack(alignment: .leading, spacing: 1) {
          ForEach(Library.grouped(meetings), id: \.label) { group in
            Text(group.label).font(.labelMedium).foregroundStyle(Color.mutedInk).padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 4)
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
          if meetings.isEmpty { Text(search.isEmpty ? "No meetings yet." : "Nothing found.").font(.ui).foregroundStyle(Color.mutedInk).padding(10) }
        }
        .padding(.horizontal, 8).padding(.bottom, 12)
      }
      if app.deleted != nil {
        HStack {
          Text("Moved to Trash").font(.ui).foregroundStyle(Color.mutedInk)
          Spacer()
          Button("Undo") { app.undoDelete() }.buttonStyle(.cue(.ghost)).keyboardShortcut("z", modifiers: [.command, .option])
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(height: 44).hairline(.top).transition(.opacity)
      }
    }
    .motion(.enter, value: app.deleted?.meeting.id)
  }

  /// What the calendar has next.
  private struct NextMeeting: View {
    let event: Event
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
      Button(action: open) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Next, at \(event.start.formatted(date: .omitted, time: .shortened))").font(.captionMedium).foregroundStyle(Color.mutedInk)
          Text(event.title).font(.uiMedium).foregroundStyle(Color.ink).lineLimit(1)
          if !event.people.isEmpty { Text(event.people.formatted(.list(type: .and))).font(.caption_).foregroundStyle(Color.mutedInk).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 8)
        .background(hovering ? Color.raised : .card, in: .rect(cornerRadius: Radius.field)).outline(.line, Radius.field).contentShape(.rect)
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
            .foregroundStyle(meeting.title.isEmpty ? Color.mutedInk : .ink).lineLimit(1)
          HStack(spacing: 6) {
            if live { LiveDot(pulses: true) }
            Text(live ? "Recording" : subtitle).font(.caption_).foregroundStyle(Color.mutedInk).monospacedDigit()
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.ink.opacity(selected ? 0.08 : hovering ? 0.04 : 0), in: .rect(cornerRadius: Radius.control)).contentShape(.rect)
      }
      .buttonStyle(.bare).onHover { hovering = $0 }.help(meeting.title)
    }

    private var subtitle: String {
      let day = Calendar.current.dateComponents([.day], from: meeting.date, to: .now).day ?? 0
      let when = meeting.date.formatted(day < 7 ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute())
      return meeting.duration < 60
        ? when : "\(when) · \(Duration.seconds(meeting.duration).formatted(.units(allowed: [.hours, .minutes], width: .narrow)))"
    }
  }
}
