import Foundation

#if canImport(AVFoundation)
  import AVFoundation
#endif

enum AudioIssue: LocalizedError {
  case noAudio, encoding, invalidSource
  var errorDescription: String? {
    switch self {
    case .noAudio:
      return "No readable audio track. Choose a local recording or a direct media file."
    case .encoding: return "Could not encode MP3. Check free space and try again."
    case .invalidSource:
      return
        "Use a local recording or direct media link. Web pages and playlists cannot be converted."
    }
  }
}

// Both targets use the same small, fixed-size LAME output buffer.
final class MP3Writer {
  private let encoder: UnsafeMutableRawPointer
  private let handle: FileHandle
  private var bytes = [UInt8](repeating: 0, count: 18432)
  private var finished = false
  private var written = 0
  init(_ url: URL) throws {
    try Data().write(to: url, options: .withoutOverwriting)
    handle = try FileHandle(forWritingTo: url)
    guard let state = gb_mp3_new() else { throw AudioIssue.encoding }
    encoder = state
  }
  deinit {
    gb_mp3_close(encoder)
    try? handle.close()
  }
  private func write(_ count: Int32) throws {
    guard count >= 0 else { throw AudioIssue.encoding }
    if count > 0 { try handle.write(contentsOf: Data(bytes.prefix(Int(count)))) }
  }
  func append(_ pcm: inout [Int16]) throws {
    guard !finished, pcm.count % 2 == 0 else { throw AudioIssue.encoding }
    try pcm.withUnsafeMutableBufferPointer { samples in
      var start = 0
      while start < samples.count {
        let frames = min(8192, (samples.count - start) / 2)
        let capacity = Int32(bytes.count)
        let count = gb_mp3_encode(
          encoder, samples.baseAddress! + start, Int32(frames), &bytes, capacity)
        try write(count)
        start += frames * 2
        written += frames
      }
    }
  }
  func finish() throws {
    guard !finished, written > 0 else { throw AudioIssue.noAudio }
    let capacity = Int32(bytes.count)
    let count = gb_mp3_flush(encoder, &bytes, capacity)
    try write(count)
    try handle.close()
    finished = true
  }
}

enum AudioExport {
  static func save(_ source: URL, to folder: URL, progress: @escaping @Sendable (Int) -> Void)
    async throws -> URL
  {
    guard source.isFileURL else { throw AudioIssue.invalidSource }
    let fm = FileManager.default
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp3")
    defer { try? fm.removeItem(at: temp) }
    try Task.checkCancellation()
    if try Files.validMP3(source) {
      try fm.copyItem(at: source, to: temp)
    } else {
      #if canImport(AVFoundation)
        try await transcode(source, to: temp, progress: progress)
      #else
        throw AudioIssue.noAudio
      #endif
    }
    try Task.checkCancellation()
    guard try Files.validMP3(temp) else { throw AudioIssue.encoding }
    let stem = String(source.deletingPathExtension().lastPathComponent.prefix(48))
      .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
    let final = Files.unused((stem.isEmpty ? "Recording" : stem) + ".mp3", in: folder)
    try fm.moveItem(at: temp, to: final)
    return final
  }

  #if canImport(AVFoundation)
    private static func transcode(
      _ source: URL, to temp: URL, progress: @escaping @Sendable (Int) -> Void
    ) async throws {
      let allowed = ["mov", "mp4", "m4v", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac", "m4b"]
      guard allowed.contains(source.pathExtension.lowercased()) else {
        throw AudioIssue.invalidSource
      }
      let asset = AVURLAsset(url: source)
      let tracks = try await asset.loadTracks(withMediaType: .audio)
      guard let track = tracks.first else { throw AudioIssue.noAudio }
      let duration = try await asset.load(.duration).seconds
      let reader = try AVAssetReader(asset: asset)
      let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false,
      ]
      let output = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: settings)
      guard reader.canAdd(output) else { throw AudioIssue.noAudio }
      reader.add(output)
      let writer = try MP3Writer(temp)
      guard reader.startReading() else { throw reader.error ?? AudioIssue.noAudio }
      defer { if reader.status == .reading { reader.cancelReading() } }
      var last = -1
      while true {
        try Task.checkCancellation()
        let more: Bool = try autoreleasepool {
          guard let sample = output.copyNextSampleBuffer() else { return false }
          guard let block = CMSampleBufferGetDataBuffer(sample) else { throw AudioIssue.encoding }
          let length = CMBlockBufferGetDataLength(block)
          guard length > 0, length % 4 == 0 else { throw AudioIssue.encoding }
          var pcm = [Int16](repeating: 0, count: length / 2)
          let status = pcm.withUnsafeMutableBytes { raw in
            CMBlockBufferCopyDataBytes(
              block, atOffset: 0, dataLength: length, destination: raw.baseAddress!)
          }
          guard status == noErr else { throw AudioIssue.encoding }
          try writer.append(&pcm)
          let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds
          if duration.isFinite, duration > 0, seconds.isFinite {
            let percent = Int(min(99.0, max(0.0, 100 * seconds / duration)))
            if percent > last {
              last = percent
              progress(percent)
            }
          }
          return true
        }
        if !more { break }
      }
      guard reader.status == .completed else { throw reader.error ?? AudioIssue.encoding }
      try writer.finish()
    }
  #endif
}
