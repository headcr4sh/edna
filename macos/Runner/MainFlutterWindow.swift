import Cocoa
import FlutterMacOS
import Security

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController.init()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    Keychain.register(messenger: flutterViewController.engine.binaryMessenger)
    let channel = FlutterMethodChannel(
      name: "edna/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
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
