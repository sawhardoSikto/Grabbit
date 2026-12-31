import AVFoundation
import Photos
import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController, UIDocumentPickerDelegate {
  private let mp3 = UIButton(type: .system)
  private var conversion: Task<Void, Never>?
  private var savingAudio = false
  private let message = UILabel()
  private let save = UIButton(type: .system)
  private let cancel = UIButton(type: .system)
  private var task: URLSessionDownloadTask?
  private var storage = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString, isDirectory: true)
  private var closing = false
  private var writing = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(red: 0.12, green: 0.086, blue: 0.067, alpha: 1)
    view.tintColor = UIColor(red: 1, green: 0.64, blue: 0.38, alpha: 1)
    let heading = UILabel()
    heading.text = "Download with Grabbit"
    heading.textColor = .white
    heading.font = .preferredFont(forTextStyle: .title2)
    heading.numberOfLines = 0
    message.textColor = .lightGray
    message.numberOfLines = 0
    message.text =
      "Save an MP4 to Photos or extract MP3 audio to Files. Share a recording or a direct media link. Keep this window open."
    save.configuration = .filled()
    save.setTitle("Save video to Photos", for: .normal)
    save.addTarget(self, action: #selector(start), for: .touchUpInside)
    mp3.configuration = .tinted()
    mp3.setTitle("Save MP3 to Files", for: .normal)
    mp3.addTarget(self, action: #selector(startMP3), for: .touchUpInside)
    cancel.setTitle("Cancel", for: .normal)
    cancel.addTarget(self, action: #selector(close), for: .touchUpInside)
    let stack = UIStackView(arrangedSubviews: [heading, message, save, mp3, cancel])
    stack.axis = .vertical
    stack.spacing = 18
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
      stack.trailingAnchor.constraint(
        equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
      stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
    ])
  }
  @objc private func startMP3() { begin(audio: true) }
  @objc private func start() { begin(audio: false) }
  private func begin(audio: Bool) {
    guard !closing, !writing else { return }
    savingAudio = audio
    mp3.isEnabled = false
    save.isEnabled = false
    message.text = audio ? "Checking MP3…" : "Preparing video…"
    do {
      try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
    } catch {
      fail(error)
      return
    }
    let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap {
      $0.attachments ?? []
    }
    let movie = UTType.movie.identifier
    if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(movie) }) {
      let folder = storage
      provider.loadFileRepresentation(forTypeIdentifier: movie) { [weak self] url, error in
        do {
          guard let url else { throw error ?? FileIssue.unsupported }
          let suffix = url.pathExtension.lowercased()
          guard ["mp4", "mov", "m4v"].contains(suffix) else { throw FileIssue.unsupported }
          let staged = Files.unused(url.lastPathComponent, in: folder)
          try FileManager.default.copyItem(at: url, to: staged)
          DispatchQueue.main.async {
            if audio { self?.prepareAudio(staged) } else { self?.importVideo(staged) }
          }
        } catch { DispatchQueue.main.async { self?.fail(error) } }
      }
      return
    }
    for type in [UTType.url.identifier, UTType.plainText.identifier] {
      if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) {
        provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] object, error in
          var url = object as? URL
          if let text = object as? String,
            let detector = try? NSDataDetector(
              types: NSTextCheckingResult.CheckingType.link.rawValue)
          {
            url = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.url
          }
          let input = url
          DispatchQueue.main.async {
            if let input { self?.download(input) } else { self?.fail(error ?? FileIssue.invalid) }
          }
        }
        return
      }
    }
    fail(audio ? FileIssue.notMP3 : FileIssue.unsupported)
  }
  private func download(_ url: URL) {
    guard !closing else { return }
    do {
      task = try Transfer(folder: storage, videoOnly: !savingAudio) {
        [weak self] bytes, total in
        DispatchQueue.main.async {
          self?.message.text =
            total > 0
            ? "\(Int(100*Double(bytes)/Double(total)))% · \(Files.mb(bytes)) / \(Files.mb(total))"
            : Files.mb(bytes)
        }
      } finish: { [weak self] result in
        DispatchQueue.main.async {
          switch result {
          case .success(let file):
            if self?.savingAudio == true {
              self?.prepareAudio(file)
            } else {
              self?.importVideo(file)
            }
          case .failure(let error): self?.fail(error)
          }
        }
      }.start(url)
    } catch { fail(error) }
  }
  private func prepareAudio(_ url: URL) {
    guard !closing else { return }
    message.text = "Preparing MP3…"
    conversion = Task {
      defer { conversion = nil }
      do {
        if url.pathExtension.lowercased() == "mp3", try Files.validMP3(url) {
          exportAudio(url)
          return
        }
        let result = try await AudioExport.save(url, to: storage) { [weak self] percent in
          DispatchQueue.main.async {
            if self?.conversion != nil { self?.message.text = "Encoding MP3 · \(percent)%" }
          }
        }
        exportAudio(result)
      } catch { fail(error) }
    }
  }
  private func exportAudio(_ url: URL) {
    guard !closing else { return }
    writing = true
    cancel.isEnabled = false
    message.text = "Choose a folder in Files."
    let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    picker.delegate = self
    picker.isModalInPresentation = true
    present(picker, animated: true)
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
  {
    writing = false
    close()
  }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    fail(CancellationError())
    message.text = "Save cancelled. You can try again."
  }
  private func importVideo(_ url: URL) {
    guard !closing else { return }
    writing = true
    cancel.isEnabled = false
    message.text = "Saving to Photos…"
    Task {
      do {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else { throw FileIssue.unsupported }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
          throw NSError(
            domain: "Grabbit", code: 1,
            userInfo: [
              NSLocalizedDescriptionKey:
                "Allow Grabbit to add videos in Settings → Privacy & Security → Photos."
            ])
        }
        try await PHPhotoLibrary.shared().performChanges {
          PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
        }
        writing = false
        cancel.isEnabled = true
        cancel.setTitle("Done", for: .normal)
        save.isHidden = true
        mp3.isHidden = true
        message.text = "Video saved to Photos."
        try? FileManager.default.removeItem(at: storage)
      } catch { fail(error) }
    }
  }
  private func fail(_ error: Error) {
    guard !closing else { return }
    writing = false
    message.text = error.localizedDescription
    cancel.isEnabled = true
    save.isEnabled = true
    mp3.isEnabled = true
    try? FileManager.default.removeItem(at: storage)
  }
  @objc private func close() {
    guard !writing else { return }
    closing = true
    task?.cancel()
    conversion?.cancel()
    try? FileManager.default.removeItem(at: storage)
    extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
  }
}
