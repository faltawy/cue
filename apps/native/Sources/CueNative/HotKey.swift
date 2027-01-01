import Carbon.HIToolbox
import Foundation

/// A shortcut that works in every app.
@MainActor
final class HotKey {
  private static var actions: [UInt32: () -> Void] = [:]
  private var key: EventHotKeyRef?

  init(_ code: Int, _ modifiers: Int, action: @escaping () -> Void) {
    let id = UInt32(Self.actions.count + 1)
    if Self.actions.isEmpty {
      var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      let handler: EventHandlerUPP = { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
        MainActor.assumeIsolated { HotKey.actions[id.id]?() }
        return noErr
      }
      InstallEventHandler(GetApplicationEventTarget(), handler, 1, &pressed, nil, nil)
    }
    Self.actions[id] = action
    let status = RegisterEventHotKey(
      UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x4375_654E, id: id), GetApplicationEventTarget(), 0, &key)
    if status != noErr { Log.error("another app already uses the coach's shortcut", NSError(domain: NSOSStatusErrorDomain, code: Int(status))) }
  }
}
