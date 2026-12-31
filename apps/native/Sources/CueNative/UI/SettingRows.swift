import SwiftUI

struct SettingHeading: View {
  let title: String
  let detail: String
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.uiMedium).foregroundStyle(Color.foreground)
      Text(detail).font(.label).foregroundStyle(Color.mutedForeground).fixedSize(horizontal: false, vertical: true)
    }
  }
}

struct SettingRow<Control: View>: View {
  let title: String
  let detail: String
  /// The control goes beside the words, or under them.
  var beside = false
  @ViewBuilder let control: Control

  var body: some View {
    if beside {
      HStack(spacing: 16) {
        SettingHeading(title: title, detail: detail)
        Spacer(minLength: 0)
        control
      }
    } else {
      VStack(alignment: .leading, spacing: 8) {
        SettingHeading(title: title, detail: detail)
        control
      }
    }
  }
}

struct SettingSwitch: View {
  let title: String
  let detail: String
  @Binding var isOn: Bool
  var body: some View {
    SettingRow(title: title, detail: detail, beside: true) { Toggle(title, isOn: $isOn).toggleStyle(CueSwitch()) }
  }
}

struct SettingField: View {
  let prompt: String
  @Binding var text: String
  var secret = false
  var lines = 1...1
  @FocusState private var focused: Bool
  private var hint: Text { Text(prompt).foregroundStyle(Color.mutedForeground) }

  var body: some View {
    Group {
      if secret {
        // A key isn't a password: this keeps macOS from covering the page with its "Passwords…" button.
        SecureField(text: $text, prompt: hint) { EmptyView() }.textContentType(.oneTimeCode)
      } else if lines == 1...1 {
        TextField(text: $text, prompt: hint) { EmptyView() }
      } else {
        TextField(text: $text, prompt: hint, axis: .vertical) { EmptyView() }.lineLimit(lines).padding(.vertical, 6)
      }
    }
    .truncationMode(.tail).focused($focused).modifier(FieldChrome(focused: focused))
  }
}

/// A key kept in the Keychain, saved as it is entered.
struct KeyField: View {
  let account: String
  @State private var key = ""
  @State private var problem: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingField(prompt: "Paste your key", text: $key, secret: true)
      if let problem { Notice(text: problem) }
    }
    .onAppear { key = Keys.load(account) }
    .onChange(of: key) {
      do {
        try Keys.save(key, for: account)
        problem = nil
      } catch { problem = error.localizedDescription }
    }
  }
}
