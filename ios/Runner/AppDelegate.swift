import UIKit
import Flutter
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // Kilo: trim and compress clips of sets (lib/features/clips).
    if let registrar = self.registrar(forPlugin: "KiloClips") {
      KiloClips.register(messenger: registrar.messenger())
    }
    // Exclude the documents folder from iCloud backup.
    try! setExcludeFromiCloudBackup(isExcluded: true)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

private func setExcludeFromiCloudBackup(isExcluded: Bool) throws {
    var fileOrDirectoryURL = try! FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = isExcluded
    try fileOrDirectoryURL.setResourceValues(values)
}

/// Kilo: on-device trim, compression and motion analysis of set clips.
/// Channel `kilo/clips`: `export` and `analyze`. No audio is kept.
enum KiloClips {
  private static let queue = DispatchQueue(label: "kilo.clips", qos: .userInitiated)

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kilo/clips", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "export": export(args, result)
      case "analyze": analyze(args, result)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func fail(_ result: @escaping FlutterResult, _ code: String, _ msg: String) {
    DispatchQueue.main.async { result(FlutterError(code: code, message: msg, details: nil)) }
  }

  private static func export(_ a: [String: Any], _ result: @escaping FlutterResult) {
    guard let input = a["input"] as? String, let output = a["output"] as? String,
          let startMs = (a["startMs"] as? NSNumber)?.intValue,
          let endMs = (a["endMs"] as? NSNumber)?.intValue
    else { return fail(result, "bad_args", "input, output, startMs and endMs are required") }
    let height = (a["height"] as? NSNumber)?.intValue ?? 480
    let asset = AVURLAsset(url: URL(fileURLWithPath: input))
    guard let track = asset.tracks(withMediaType: .video).first else {
      return fail(result, "no_video", "The file has no video track")
    }
    let total = CMTimeGetSeconds(asset.duration)
    let start = max(0, Double(startMs) / 1000)
    let end = min(total, Double(endMs) / 1000)
    guard end > start else { return fail(result, "bad_range", "Empty trim range") }
    let range = CMTimeRange(
      start: CMTime(seconds: start, preferredTimescale: 600),
      end: CMTime(seconds: end, preferredTimescale: 600))

    // Video track only (drops audio), keeping the orientation.
    let comp = AVMutableComposition()
    guard let ctrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { return fail(result, "composition", "Could not create the composition") }
    do { try ctrack.insertTimeRange(range, of: track, at: .zero) }
    catch { return fail(result, "composition", error.localizedDescription) }
    ctrack.preferredTransform = track.preferredTransform

    let preset = height >= 720 ? AVAssetExportPreset1280x720 : AVAssetExportPreset640x480
    guard let session = AVAssetExportSession(asset: comp, presetName: preset) else {
      return fail(result, "export", "Could not start the export")
    }
    let outUrl = URL(fileURLWithPath: output)
    try? FileManager.default.createDirectory(
      at: outUrl.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: outUrl)
    session.outputURL = outUrl
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true
    session.exportAsynchronously {
      switch session.status {
      case .completed:
        let bytes = (try? FileManager.default.attributesOfItem(atPath: output)[.size] as? NSNumber)?.intValue ?? 0
        try? FileManager.default.removeItem(atPath: input)
        let out: [String: Any] = ["durationMs": Int((end - start) * 1000), "bytes": bytes]
        DispatchQueue.main.async { result(out) }
      default:
        fail(result, "export", session.error?.localizedDescription ?? "Export failed")
      }
    }
  }

  /// Frame differences at about 4 fps; keeps the window with motion plus 0.5 s.
  private static func analyze(_ a: [String: Any], _ result: @escaping FlutterResult) {
    guard let input = a["input"] as? String else {
      return fail(result, "bad_args", "input is required")
    }
    queue.async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: input))
      let totalMs = Int(CMTimeGetSeconds(asset.duration) * 1000)
      let whole: [String: Any] = ["startMs": 0, "endMs": totalMs]
      guard totalMs > 2000 else { return DispatchQueue.main.async { result(whole) } }
      let gen = AVAssetImageGenerator(asset: asset)
      gen.appliesPreferredTrackTransform = true
      gen.maximumSize = CGSize(width: 64, height: 64)
      gen.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
      gen.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
      var frames: [[UInt8]] = []
      var times: [Int] = []
      var t = 0
      while t <= totalMs {
        if let img = try? gen.copyCGImage(at: CMTime(value: Int64(t), timescale: 1000), actualTime: nil),
           let px = gray(img) {
          frames.append(px)
          times.append(t)
        }
        t += 250
      }
      guard frames.count > 4 else { return DispatchQueue.main.async { result(whole) } }
      var diffs: [Double] = []
      for i in 1..<frames.count {
        var sum = 0
        let n = min(frames[i].count, frames[i - 1].count)
        for j in 0..<n { sum += abs(Int(frames[i][j]) - Int(frames[i - 1][j])) }
        diffs.append(Double(sum) / Double(max(n, 1)))
      }
      // Relative to the clip's own quiet level (camera noise, shake), so a
      // small lifter far from the phone still counts as motion.
      let sorted = diffs.sorted()
      let quiet = sorted[sorted.count / 5]
      let peak = sorted.last ?? 0
      guard peak - quiet > 0.1 else { return DispatchQueue.main.async { result(whole) } }
      let threshold = quiet + (peak - quiet) * 0.3
      let active = diffs.enumerated().filter { $0.element >= threshold }.map { $0.offset }
      guard let first = active.first, let last = active.last else {
        return DispatchQueue.main.async { result(whole) }
      }
      let startMs = max(0, times[first] - 500)
      let endMs = min(totalMs, times[last + 1] + 500)
      let out: [String: Any] = endMs - startMs < 1000 ? whole : ["startMs": startMs, "endMs": endMs]
      DispatchQueue.main.async { result(out) }
    }
  }

  private static func gray(_ img: CGImage) -> [UInt8]? {
    let w = 32, h = 32
    var px = [UInt8](repeating: 0, count: w * h)
    // The context must draw while the buffer pointer is valid: `&px` passed
    // to the initialiser is only valid for that call.
    let ok = px.withUnsafeMutableBytes { buf -> Bool in
      guard let ctx = CGContext(
        data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      ctx.interpolationQuality = .low
      ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    return ok ? px : nil
  }
}
