import Cocoa
import FlutterMacOS
import Security

class MainFlutterWindow: NSWindow, NSDraggingSource {
  private var mousePress: NSEvent?
  private var dragResult: FlutterResult?
  private var windowState: WindowState?

  // The Flutter gesture crosses the platform channel asynchronously. AppKit
  // needs the original mouse-down event even if another event has arrived.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown { mousePress = event }
    if event.type == .leftMouseUp { mousePress = nil }
    super.sendEvent(event)
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController.init()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // The smallest window E.D.N.A. can be used in.
    self.contentMinSize = NSSize(width: 600, height: 400)

    RegisterGeneratedPlugins(registry: flutterViewController)
    Keychain.register(messenger: flutterViewController.engine.binaryMessenger)
    windowState = WindowState(window: self, messenger: flutterViewController.engine.binaryMessenger)
    let channel = FlutterMethodChannel(
      name: "edna/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "dragFile" || call.method == "revealFile" {
        guard let window = self, let path = call.arguments as? String, path.hasPrefix("/"),
          FileManager.default.isReadableFile(atPath: path)
        else {
          return result(FlutterError(code: "file", message: "Cannot access screenshot", details: nil))
        }
        let url = URL(fileURLWithPath: path)
        if call.method == "revealFile" {
          NSWorkspace.shared.activateFileViewerSelecting([url])
          return result(nil)
        }
        return window.dragFile(url, result: result)
      }
      guard call.method == "copyImage" else { return result(FlutterMethodNotImplemented) }
      guard let png = call.arguments as? FlutterStandardTypedData else {
        return result(FlutterError(code: "arguments", message: "Expected PNG bytes", details: nil))
      }
      NSPasteboard.general.clearContents()
      if NSPasteboard.general.setData(png.data, forType: .png) {
        result(nil)
      } else {
        result(FlutterError(code: "clipboard", message: "Could not copy image", details: nil))
      }
    }

    super.awakeFromNib()
  }

  private func dragFile(_ url: URL, result: @escaping FlutterResult) {
    guard let view = contentView, let press = mousePress, dragResult == nil,
      NSEvent.pressedMouseButtons & 1 != 0
    else { return result(nil) }

    // The icon is only the drag preview. The pasteboard carries the file URL.
    let item = NSDraggingItem(pasteboardWriter: url as NSURL)
    let point = view.convert(press.locationInWindow, from: nil)
    item.setDraggingFrame(
      NSRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32),
      contents: NSWorkspace.shared.icon(forFile: url.path))
    dragResult = result
    _ = view.beginDraggingSession(with: [item], event: press, source: self)
  }

  func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
    -> NSDragOperation
  {
    return .copy
  }

  func draggingSession(
    _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
  ) {
    // AppKit can consume mouse-up during a drag. Release Flutter's button
    // state so the next click starts a fresh gesture, even after cancellation.
    if let press = mousePress, let up = NSEvent.mouseEvent(
      with: .leftMouseUp, location: mouseLocationOutsideOfEventStream,
      modifierFlags: NSEvent.modifierFlags, timestamp: ProcessInfo.processInfo.systemUptime,
      windowNumber: windowNumber, context: nil, eventNumber: press.eventNumber,
      clickCount: press.clickCount, pressure: 0)
    {
      mousePress = nil
      contentViewController?.mouseUp(with: up)
    }
    let result = dragResult
    dragResult = nil
    result?(nil)
  }
}

/// Keep AppKit's user frame behind both Zoom and native fullscreen.
private final class WindowState: NSObject, NSWindowDelegate {
  private unowned let window: NSWindow
  private let channel: FlutterMethodChannel
  private var switchingFullscreen = false

  init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(name: "edna/window-state", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "restore", let state = self else {
        return result(FlutterMethodNotImplemented)
      }
      result(state.restore(call.arguments as? [String: Any] ?? [:]))
    }
  }

  private func restore(_ saved: [String: Any]) -> Bool {
    let fullscreen = window.styleMask.contains(.fullScreen)
    if !fullscreen {
      restoreFrame(saved)
      if saved["maximized"] as? Bool == true && !window.isZoomed {
        window.zoom(nil)
      }
    }
    window.delegate = self
    if !fullscreen && saved["fullscreen"] as? Bool == true {
      window.toggleFullScreen(nil)
      return true
    }
    changed()
    return fullscreen
  }

  private func restoreFrame(_ saved: [String: Any]) {
    var frame = window.frame
    if let x = saved["x"] as? Int, let y = saved["y"] as? Int {
      frame.origin = NSPoint(x: x, y: y)
    }
    if let width = saved["width"] as? Int, let height = saved["height"] as? Int {
      frame.size = NSSize(width: width, height: height)
    }
    let least = window.frameRect(forContentRect: NSRect(origin: .zero, size: window.contentMinSize)).size
    frame.size.width = max(frame.width, least.width)
    frame.size.height = max(frame.height, least.height)
    guard frame != window.frame else { return }

    // The old display may have disappeared or changed resolution.
    let center = NSPoint(x: frame.midX, y: frame.midY)
    let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? window.screen ?? NSScreen.main
    guard let area = screen?.visibleFrame else { return }
    frame.size.width = min(frame.width, area.width)
    frame.size.height = min(frame.height, area.height)
    frame.origin.x = max(area.minX, min(frame.minX, area.maxX - frame.width))
    frame.origin.y = max(area.minY, min(frame.minY, area.maxY - frame.height))
    window.setFrame(frame, display: true)
  }

  // AppKit runs the zoom animation in a nested run loop. Read the final
  // frame when it returns to the default mode.
  private func frameChanged() {
    guard !switchingFullscreen else { return }
    NSObject.cancelPreviousPerformRequests(withTarget: self)
    perform(#selector(changed), with: nil, afterDelay: 0)
  }

  @objc private func changed() {
    guard !switchingFullscreen, !window.isMiniaturized else { return }
    let fullscreen = window.styleMask.contains(.fullScreen)
    var state: [String: Any] = ["fullscreen": fullscreen]
    if !fullscreen {
      let maximized = window.isZoomed
      state["maximized"] = maximized
      if !maximized {
        let frame = window.frame
        state["x"] = Int(frame.minX.rounded())
        state["y"] = Int(frame.minY.rounded())
        state["width"] = Int(frame.width.rounded())
        state["height"] = Int(frame.height.rounded())
      }
    }
    channel.invokeMethod("changed", arguments: state)
  }

  private func fullscreenChanged() {
    switchingFullscreen = false
    changed()
  }

  func windowWillClose(_ notification: Notification) {
    NSObject.cancelPreviousPerformRequests(withTarget: self)
    changed()
    window.delegate = nil
  }

  func windowDidMove(_ notification: Notification) { frameChanged() }
  func windowDidResize(_ notification: Notification) { frameChanged() }
  func windowWillEnterFullScreen(_ notification: Notification) { switchingFullscreen = true }
  func windowWillExitFullScreen(_ notification: Notification) { switchingFullscreen = true }
  func windowDidEnterFullScreen(_ notification: Notification) { fullscreenChanged() }
  func windowDidExitFullScreen(_ notification: Notification) { fullscreenChanged() }
  func windowDidFailToEnterFullScreen(_ window: NSWindow) { fullscreenChanged() }
  func windowDidFailToExitFullScreen(_ window: NSWindow) { fullscreenChanged() }
}

/// "edna/keychain": read, write and delete a secret of E.D.N.A. in the login
/// keychain - a generic password of the service com.cathive.edna, one account
/// per key. See `lib/secrets/keychain.dart`.
///
/// The login keychain, not the data protection keychain: that one needs
/// Keychain Sharing and with it a provisioning profile, which would tie the
/// app to the Mac it was built on.
enum Keychain {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "edna/keychain", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard let args = call.arguments as? [String: Any],
        let key = args["key"] as? String
      else {
        result(FlutterError(code: "arguments", message: "No key", details: nil))
        return
      }
      let item: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.cathive.edna",
        kSecAttrAccount as String: key,
      ]
      switch call.method {
      case "read":
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound {
          result(nil)
        } else if status == errSecSuccess, let data = found as? Data {
          result(String(data: data, encoding: .utf8))
        } else {
          result(failure(status))
        }
      case "write":
        let data = Data((args["value"] as? String ?? "").utf8)
        var status = SecItemUpdate(
          item as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
          var add = item
          add[kSecValueData as String] = data
          add[kSecAttrLabel as String] = "E.D.N.A. (\(key))"
          status = SecItemAdd(add as CFDictionary, nil)
        }
        result(status == errSecSuccess ? nil : failure(status))
      case "delete":
        let status = SecItemDelete(item as CFDictionary)
        result(status == errSecSuccess || status == errSecItemNotFound ? nil : failure(status))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func failure(_ status: OSStatus) -> FlutterError {
    let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
    return FlutterError(code: "keychain", message: message, details: nil)
  }
}
