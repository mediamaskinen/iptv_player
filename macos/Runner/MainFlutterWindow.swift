import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    let channel = FlutterMethodChannel(
      name: "app.window/fullscreen",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(false)
        return
      }
      switch call.method {
      case "enter":
        if !self.styleMask.contains(.fullScreen) {
          self.toggleFullScreen(nil)
        }
        result(true)
      case "exit":
        if self.styleMask.contains(.fullScreen) {
          self.toggleFullScreen(nil)
        }
        result(true)
      case "toggle":
        self.toggleFullScreen(nil)
        result(self.styleMask.contains(.fullScreen))
      case "isFullscreen":
        result(self.styleMask.contains(.fullScreen))
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
