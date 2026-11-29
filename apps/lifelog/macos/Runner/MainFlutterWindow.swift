import Cocoa
import FlutterMacOS
import ServiceManagement

class MainFlutterWindow: NSWindow {
  private let platform = LifelogPlatform()

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.isReleasedWhenClosed = false

    RegisterGeneratedPlugins(registry: flutterViewController)
    platform.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}


/// Native functions for the lifelog app: input idle time, launch at login,
/// and system events (sleep, wake, screen, lock).
class LifelogPlatform: NSObject, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var observers: [(NotificationCenter, NSObjectProtocol)] = []

  func register(with messenger: FlutterBinaryMessenger) {
    let methods = FlutterMethodChannel(name: "lifelog/platform", binaryMessenger: messenger)
    methods.setMethodCallHandler { call, result in
      switch call.method {
      case "idleSeconds":
        let anyInput = CGEventType(rawValue: ~0)!
        result(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput))
      case "launchAtLogin":
        if #available(macOS 13.0, *) {
          result(SMAppService.mainApp.status == .enabled)
        } else {
          result(false)
        }
      case "setLaunchAtLogin":
        if #available(macOS 13.0, *) {
          do {
            if call.arguments as? Bool == true {
              try SMAppService.mainApp.register()
            } else {
              try SMAppService.mainApp.unregister()
            }
            result(nil)
          } catch {
            result(FlutterError(code: "login_item", message: error.localizedDescription, details: nil))
          }
        } else {
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    FlutterEventChannel(name: "lifelog/platform_events", binaryMessenger: messenger)
      .setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    let workspace = NSWorkspace.shared.notificationCenter
    observe(workspace, NSWorkspace.willSleepNotification, "system_sleep")
    observe(workspace, NSWorkspace.didWakeNotification, "system_wake")
    observe(workspace, NSWorkspace.screensDidSleepNotification, "screen_off")
    observe(workspace, NSWorkspace.screensDidWakeNotification, "screen_on")
    let distributed = DistributedNotificationCenter.default()
    observe(distributed, Notification.Name("com.apple.screenIsLocked"), "locked")
    observe(distributed, Notification.Name("com.apple.screenIsUnlocked"), "unlocked")
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    for (center, token) in observers {
      center.removeObserver(token)
    }
    observers.removeAll()
    sink = nil
    return nil
  }

  private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ type: String) {
    let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
      let now = Int(Date().timeIntervalSince1970 * 1000)
      self?.sink?(["t": now, "type": type])
    }
    observers.append((center, token))
  }
}
