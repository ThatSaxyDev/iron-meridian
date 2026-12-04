import AVFAudio
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioSessionChannel: FlutterMethodChannel?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "dev.ironfreight/audio_session",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    audioSessionChannel = channel
    channel.setMethodCallHandler { call, result in
      let session = AVAudioSession.sharedInstance()
      do {
        switch call.method {
        case "activate":
          try session.setCategory(.playback)
          try session.setActive(true)
        case "deactivate":
          try session.setActive(false, options: .notifyOthersOnDeactivation)
        default:
          return result(FlutterMethodNotImplemented)
        }
        result(nil)
      } catch {
        result(FlutterError(code: "audio_session", message: error.localizedDescription, details: nil))
      }
    }
    let notifications = NotificationCenter.default
    notifications.addObserver(
      self, selector: #selector(audioInterrupted(_:)),
      name: AVAudioSession.interruptionNotification, object: nil
    )
    notifications.addObserver(
      self, selector: #selector(audioServicesReset),
      name: AVAudioSession.mediaServicesWereResetNotification, object: nil
    )
  }

  @objc private func audioInterrupted(_ notification: Notification) {
    guard let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          type == AVAudioSession.InterruptionType.ended.rawValue,
          let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
          AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
    else { return }
    audioServicesReset()
  }

  @objc private func audioServicesReset() {
    guard UIApplication.shared.applicationState != .background else { return }
    audioSessionChannel?.invokeMethod("recover", arguments: nil)
  }
}
