import Foundation

@main struct CheckEncoder {
  static func main() async throws {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let url = dir.appendingPathComponent("Test.mp3")
    let writer = try MP3Writer(url)
    var pcm = [Int16](repeating: 0, count: 44100 * 2)
    try writer.append(&pcm)
    try writer.append(&pcm)
    try writer.finish()
    let valid = try Files.validMP3(url)
    precondition(valid)
    let copy = try await AudioExport.save(url, to: dir) { _ in }
    precondition(copy.lastPathComponent == "Test (1).mp3")
    let same = try Data(contentsOf: url) == Data(contentsOf: copy)
    precondition(same)
    #if canImport(AVFoundation)
      let clip = URL(fileURLWithPath: "Tests/clip.mp4")
      let audio = try await AudioExport.save(clip, to: dir) { _ in }
      let good = try Files.validMP3(audio)
      precondition(good && audio.lastPathComponent == "clip.mp3")
      let n = try Data(contentsOf: audio).count
      precondition((40000...60000).contains(n))
      print("PASS AVFoundation MP4 to MP3")
    #endif
    print(
      "PASS two seconds of stereo silence encoded and copied without loss, filename collision handled"
    )
  }
}
