import AVFoundation
#if os(iOS)
import Flutter
import UIKit
#else
import Cocoa
import FlutterMacOS
#endif

// PCM loops run on the player's native loop counter. Individual effects share
// the active session, so finishing a short cue cannot stop a continuous bed.
final class RailAudio: NSObject {
  private var loops: [String: AVAudioPlayer] = [:]
  private var effects: [String: [AVAudioPlayer]] = [:]
  private var current: [Int: AVAudioPlayer] = [:]
  private var currentConsole: [Int: AVAudioPlayer] = [:]
  private var sessionActive = false
  private var interrupted = false

  override init() {
    super.init()
    #if os(iOS)
    NotificationCenter.default.addObserver(
      self, selector: #selector(interruption(_:)),
      name: AVAudioSession.interruptionNotification, object: nil
    )
    #endif
  }

  func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "dev.ironmeridian/rail_audio", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(FlutterMethodNotImplemented) }
      self.handle(call, result: result)
    }
  }

  private var canPlay: Bool {
    #if os(iOS)
    return !interrupted && UIApplication.shared.applicationState == .active
    #else
    return true
    #endif
  }

  func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    do {
      switch call.method {
      case "prepare":
        for name in call.arguments as? [String] ?? [] where effects[name] == nil {
          let voice = try player(name)
          voice.prepareToPlay()
          effects[name] = [voice]
        }
      case "loop", "play":
        guard let args = call.arguments as? [String: Any],
              let name = args["name"] as? String,
              let gain = args["gain"] as? Double else {
          return result(FlutterError(code: "invalid_audio", message: "Missing sound or gain", details: nil))
        }
        let pan = Float(args["pan"] as? Double ?? 0)
        if call.method == "loop" {
          try setLoop(name, gain: Float(gain), rate: Float(args["rate"] as? Double ?? 1), pan: pan)
        } else if canPlay, let id = args["id"] as? Int {
          try playEffect(
            name, id: id, gain: Float(gain), pan: pan,
            isConsole: args["console"] as? Bool ?? false
          )
        }
      case "spatial":
        current = current.filter { $0.value.isPlaying }
        for cue in call.arguments as? [[String: Any]] ?? [] {
          guard let id = cue["id"] as? Int, let voice = current[id],
                let gain = cue["gain"] as? Double, let pan = cue["pan"] as? Double else { continue }
          voice.pan = Float(pan)
          voice.setVolume(Float(gain), fadeDuration: 0.035)
        }
      case "stopVoices":
        for id in call.arguments as? [Int] ?? [] {
          current.removeValue(forKey: id)?.stop()
        }
      case "stopEffects":
        stopEffects()
      case "dispose":
        stopEffects()
        loops.values.forEach { $0.stop() }
        loops.removeAll()
        effects.removeAll()
      default:
        return result(FlutterMethodNotImplemented)
      }
      result(nil)
    } catch {
      result(FlutterError(code: "rail_audio", message: error.localizedDescription, details: nil))
    }
  }

  private func player(_ name: String) throws -> AVAudioPlayer {
    let asset = "assets/rail_audio/\(name).wav"
    let key = FlutterDartProject.lookupKey(forAsset: asset)
    let bundled = Bundle.main.url(forResource: key, withExtension: nil)
    let framework = Bundle.main.privateFrameworksURL?
      .appendingPathComponent("App.framework")
    let assetURL = bundled ?? framework.flatMap { Bundle(url: $0) }?
      .url(forResource: "flutter_assets/\(asset)", withExtension: nil)
    guard let assetURL else { throw CocoaError(.fileNoSuchFile) }
    return try AVAudioPlayer(contentsOf: assetURL)
  }

  private func activate() throws {
    if sessionActive { return }
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playback)
    try session.setActive(true)
    #endif
    sessionActive = true
  }

  private func setLoop(_ name: String, gain: Float, rate: Float, pan: Float) throws {
    if gain <= 0 {
      loops[name]?.volume = 0
      loops[name]?.pause()
      return
    }
    let voice: AVAudioPlayer
    if let existing = loops[name] {
      voice = existing
    } else {
      voice = try player(name)
      voice.numberOfLoops = -1
      voice.enableRate = name != "machine_ambience"
      voice.prepareToPlay()
      loops[name] = voice
    }
    voice.pan = pan
    if voice.isPlaying {
      voice.setVolume(gain, fadeDuration: 0.035)
    } else {
      voice.volume = gain
    }
    if voice.enableRate { voice.rate = rate }
    if !voice.isPlaying && canPlay {
      try activate()
      if !voice.play() {
        sessionActive = false
        throw CocoaError(.fileReadUnknown)
      }
    }
  }

  private func playEffect(
    _ name: String, id: Int, gain: Float, pan: Float, isConsole: Bool
  ) throws {
    if isConsole {
      currentConsole = currentConsole.filter { $0.value.isPlaying }
      let limit = name == "train_critical" ? 5 : 4
      if currentConsole.count >= limit { return }
    } else {
      current = current.filter { $0.value.isPlaying }
      if current.count >= 18 { return }
    }
    var voices = effects[name] ?? []
    let voice: AVAudioPlayer
    if let available = voices.first(where: { !$0.isPlaying }) {
      voice = available
    } else if voices.count < 3 {
      voice = try player(name)
      voices.append(voice)
      effects[name] = voices
    } else {
      return
    }
    try activate()
    voice.currentTime = 0
    voice.volume = gain
    voice.pan = pan
    guard voice.play() else { return }
    if isConsole {
      currentConsole[id] = voice
    } else {
      current[id] = voice
    }
  }

  private func stopEffects() {
    current.values.forEach { $0.stop() }
    current.removeAll()
    currentConsole.values.forEach { $0.stop() }
    currentConsole.removeAll()
  }

  #if os(iOS)
  @objc private func interruption(_ notification: Notification) {
    guard let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else {
      return
    }
    if type == AVAudioSession.InterruptionType.began.rawValue {
      sessionActive = false
      interrupted = true
      stopEffects()
    } else {
      interrupted = false
      guard UIApplication.shared.applicationState == .active,
            loops.values.contains(where: { $0.volume > 0 }) else { return }
      do {
        try activate()
        for voice in loops.values where voice.volume > 0 && !voice.isPlaying {
          voice.play()
        }
      } catch {
        sessionActive = false
      }
    }
  }
  #endif
}
