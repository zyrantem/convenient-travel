import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    configurePinnedAppCheckDebugToken()
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func configurePinnedAppCheckDebugToken() {
    guard let token = Bundle.main.infoDictionary?["FIRAAppCheckDebugToken"] as? String,
          !token.isEmpty,
          !token.hasPrefix("$(") else {
      NSLog(
        "App Check: no pinned debug token in Info.plist. "
          + "Set APP_CHECK_DEBUG_TOKEN in dart_defines.json and rebuild."
      )
      return
    }

    // Env vars are read once when the native debug provider is created.
    setenv("AppCheckDebugToken", token, 1)
    setenv("FIRAAppCheckDebugToken", token, 1)

    // Fallback for SDK versions/paths that read the cached local token instead.
    UserDefaults.standard.set(token, forKey: "GACAppCheckDebugToken")

    NSLog("App Check: pinned debug token %@", String(token.prefix(8)) + "…")
  }
}
