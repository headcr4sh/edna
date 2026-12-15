import UIKit
import Flutter

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // E.D.N.A. is often a dashboard beside the game that nobody touches for
    // a long time, so the screen stays on while it is in front.
    application.isIdleTimerDisabled = true
    if let messenger = registrar(forPlugin: "EdnaWindow")?.messenger() {
      let channel = FlutterMethodChannel(name: "edna/window", binaryMessenger: messenger)
      channel.setMethodCallHandler { call, result in
        guard call.method == "copyImage" else { return result(FlutterMethodNotImplemented) }
        guard let png = call.arguments as? FlutterStandardTypedData else {
          return result(FlutterError(code: "arguments", message: "Expected PNG bytes", details: nil))
        }
        UIPasteboard.general.setData(png.data, forPasteboardType: "public.png")
        result(nil)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
