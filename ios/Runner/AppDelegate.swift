import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IncomingPdfPlugin") {
      IncomingPdfPlugin.register(with: registrar)
    }
  }
}

/// Receives PDFs sent from other apps and hands readable copies to Dart.
final class IncomingPdfPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private var channel: FlutterMethodChannel?
  private var pending: [[String: String]] = []

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = IncomingPdfPlugin()
    let channel = FlutterMethodChannel(
      name: "study_pdf/incoming", binaryMessenger: registrar.messenger())
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addSceneDelegate(instance)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "takePending" else {
      result(FlutterMethodNotImplemented)
      return
    }
    result(pending)
    pending = []
  }

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    return receive(connectionOptions?.urlContexts ?? [])
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    return receive(URLContexts)
  }

  private func receive(_ contexts: Set<UIOpenURLContext>) -> Bool {
    let urls = contexts.map { $0.url }.filter {
      $0.isFileURL && $0.pathExtension.lowercased() == "pdf"
    }
    for url in urls {
      // Files opened in place are only readable inside this security scope.
      let scoped = url.startAccessingSecurityScopedResource()
      DispatchQueue.global(qos: .userInitiated).async {
        let item = Self.copyToTemporary(url)
        if scoped { url.stopAccessingSecurityScopedResource() }
        DispatchQueue.main.async {
          self.pending.append(item)
          self.channel?.invokeMethod("available", arguments: nil)
        }
      }
    }
    return !urls.isEmpty
  }

  private static func copyToTemporary(_ url: URL) -> [String: String] {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let target = folder.appendingPathComponent(url.lastPathComponent)
    var coordinationError: NSError?
    var copyError: Error?
    // Coordination also downloads files that are still only in iCloud.
    NSFileCoordinator().coordinate(
      readingItemAt: url, options: [], error: &coordinationError
    ) { readable in
      do {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.copyItem(at: readable, to: target)
      } catch {
        copyError = error
      }
    }
    if let error = coordinationError ?? copyError {
      return ["error": error.localizedDescription]
    }
    // Inbox files are throwaway copies made by iOS for this app.
    if url.path.contains("/Documents/Inbox/") {
      try? files.removeItem(at: url)
    }
    return ["path": target.path, "name": url.lastPathComponent]
  }
}
