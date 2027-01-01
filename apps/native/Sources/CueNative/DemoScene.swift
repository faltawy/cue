import SwiftUI

/// The coach over a made-up video call, in one window, so that a picture of it has nobody's real screen in it.
@MainActor
enum DemoScene {
  static func show(_ app: AppModel, in window: NSWindow) {
    let size = NSSize(width: 1_280, height: 800)
    let content = NSView(frame: NSRect(origin: .zero, size: size))
    window.toolbar = nil
    window.setContentSize(size)
    window.contentView = content
    [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].forEach { window.standardWindowButton($0)?.isHidden = true }

    let call = NSHostingView(rootView: VideoCall().ignoresSafeArea())
    call.frame = content.bounds
    content.addSubview(call)

    let (place, mode) = (FloatingPlace(), app.settings.coachMode)
    let coach = NSHostingView(rootView: FloatingView(app: app, mode: mode, place: place).ignoresSafeArea())
    coach.sizingOptions = []
    content.addSubview(coach)
    place.makeRoom = { room in
      let reach = FloatingPlace.reach
      let x = mode == .seamless ? (size.width + room.width) / 2 : size.width - 32
      coach.frame = NSRect(x: x - reach, y: size.height - 20 - reach, width: 2 * reach, height: 2 * reach)
    }
    app.capsuleOpen = CommandLine.arguments.contains("open")

    guard mode == .seamless, let meeting = app.tabs.meeting else { return }
    let subtitles = NSHostingView(rootView: SubtitlesView(meeting: meeting, settings: app.settings, width: 800))
    subtitles.frame = NSRect(x: (size.width - 860) / 2, y: 76, width: 860, height: 130)
    content.addSubview(subtitles)
  }
}

private struct VideoCall: View {
  var body: some View {
    VStack(spacing: 16) {
      HStack(spacing: 16) {
        tile("Khaled", Color(red: 0.30, green: 0.40, blue: 0.47), Color(red: 0.17, green: 0.23, blue: 0.29))
        tile("Sara", Color(red: 0.50, green: 0.39, blue: 0.35), Color(red: 0.28, green: 0.21, blue: 0.20))
      }
      HStack(spacing: 14) {
        ForEach(["mic.fill", "video.fill", "rectangle.on.rectangle", "phone.down.fill"], id: \.self) { symbol in
          Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(.white.opacity(0.9)).frame(width: 42, height: 42)
            .background(symbol == "phone.down.fill" ? Color(red: 0.76, green: 0.25, blue: 0.22) : .white.opacity(0.13), in: .circle)
        }
      }
    }
    .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.09, green: 0.09, blue: 0.10))
  }

  private func tile(_ name: String, _ light: Color, _ dark: Color) -> some View {
    LinearGradient(colors: [light, dark], startPoint: .topLeading, endPoint: .bottomTrailing)
      .overlay {
        Text(name.prefix(1)).font(.system(size: 64, weight: .medium)).foregroundStyle(.white.opacity(0.92)).frame(width: 156, height: 156)
          .background(.white.opacity(0.14), in: .circle)
      }
      .overlay(alignment: .topLeading) {
        Text(name).font(.system(size: 14, weight: .medium)).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5)
          .background(.black.opacity(0.35), in: .rect(cornerRadius: 7)).padding(14)
      }
      .clipShape(.rect(cornerRadius: 18))
  }
}
