import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private let railAudio = RailAudio()
  override func awakeFromNib() {
    backgroundColor = .black
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    let area = NSScreen.main?.visibleFrame ?? windowFrame
    self.setFrame(NSRect(x: area.midX - min(1280, area.width) / 2,
                         y: area.midY - min(800, area.height) / 2,
                         width: min(1280, area.width), height: min(800, area.height)),
                  display: true)
    self.title = "Iron Meridian"

    RegisterGeneratedPlugins(registry: flutterViewController)
    railAudio.register(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
