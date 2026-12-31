import GrabbitDesk
import GrabbitMedia
import SwiftUI

struct VideoPicker: View {
  let catalog: Catalog
  @Binding var link: String
  @Binding var choice: VideoChoice?
  @Binding var remember: Bool
  @Binding var fileName: String
  @Binding var folder: URL
  let shell: Shell

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 13) {
        AsyncImage(
          url: catalog.thumbnail?.scheme?.lowercased() == "https" ? catalog.thumbnail : nil
        ) { phase in
          if let picture = phase.image {
            picture.resizable().scaledToFit()
          } else {
            Image(systemName: catalog.entries.isEmpty ? "play.rectangle" : "list.and.film").font(
              .system(size: 26)
            ).foregroundStyle(Theme.gold)
          }
        }
        .frame(width: 104, height: 64).background(Theme.field)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        VStack(alignment: .leading, spacing: 6) {
          Text(catalog.title).font(Theme.font(15, .semibold)).lineLimit(2).help(catalog.title)
          HStack(spacing: 10) {
            if let seconds = catalog.duration {
              Label(duration(seconds), systemImage: "clock")
            }
            Text(
              catalog.entries.isEmpty
                ? "\(catalog.choices.count) MP4 options" : "Choose a playlist item")
          }.font(Theme.font(12)).foregroundStyle(Theme.muted)
        }
        Spacer(minLength: 0)
      }
      if catalog.entries.isEmpty { formats } else { playlist }
    }
  }

  private var playlist: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Choose one video to see its available formats. Up to 100 items are shown.").font(
        Theme.font(12)
      ).foregroundStyle(Theme.muted)
      ScrollView {
        LazyVStack(spacing: 3) {
          ForEach(catalog.entries) { entry in
            Button {
              link = entry.link.absoluteString
            } label: {
              HStack {
                Text(String(entry.id + 1)).foregroundStyle(Theme.gold).frame(width: 28)
                Text(entry.title).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right")
              }.padding(9).background(Theme.field, in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain)
          }
        }
      }.frame(height: 218)
    }
  }

  private var languageChoices: [VideoChoice] {
    var keys = Set<String>()
    return catalog.choices.filter { keys.insert($0.audioKey).inserted }
  }
  private var selectedAudio: String { choice?.audioKey ?? catalog.choices.first?.audioKey ?? "" }
  private var qualities: [VideoChoice] { catalog.choices.filter { $0.audioKey == selectedAudio } }
  private var formats: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        if languageChoices.count > 1 {
          Picker(
            "Audio",
            selection: Binding(
              get: { selectedAudio },
              set: { key in
                let options = catalog.choices.filter { $0.audioKey == key }
                choice = options.first(where: { $0.height == choice?.height }) ?? options.first
              })
          ) {
            ForEach(languageChoices) { track in Text(track.languageLabel).tag(track.audioKey) }
          }
        } else if let track = choice {
          Label(track.languageLabel, systemImage: "speaker.wave.2").foregroundStyle(Theme.gold)
        }
      }
      ScrollView {
        LazyVStack(spacing: 3) {
          ForEach(qualities) { format in
            row(format)
          }
        }
      }.frame(height: min(154, CGFloat(qualities.count) * 36))
      HStack(spacing: 6) {
        TextField("File name", text: $fileName).textFieldStyle(.plain).modifier(InputSurface())
        Text("." + (choice?.ext ?? "")).foregroundStyle(Theme.muted)
          .frame(minWidth: 40, alignment: .leading)
      }
      HStack {
        Image(systemName: "folder").foregroundStyle(Theme.gold)
        Text(folder.path).lineLimit(1).truncationMode(.middle).help(folder.path)
        Spacer()
        Button("Change…") { if let url = shell.pickFolder(folder) { folder = url } }.buttonStyle(
          WarmButton())
      }
      Toggle("Remember resolution (prefer original audio each time)", isOn: $remember)
        .toggleStyle(.checkbox).font(Theme.font(13))
      Text(
        "Sizes show source tracks before merging. Unknown means the server gave no size. The saved MP4 may differ. Stopping restarts the transfer."
      )
      .font(Theme.font(12)).foregroundStyle(Theme.muted).fixedSize(
        horizontal: false, vertical: true)
    }
  }
  private func row(_ format: VideoChoice) -> some View {
    let selected = choice?.id == format.id
    return Button {
      choice = format
    } label: {
      HStack(spacing: 8) {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(
          selected ? Theme.success : Theme.muted)
        Text(format.label).font(Theme.font(13, .semibold)).frame(width: 106, alignment: .leading)
        Text(format.dimensions).frame(width: 92, alignment: .leading)
        Text(format.ext.uppercased()).frame(width: 52, alignment: .leading)
        Text(format.codec).foregroundStyle(Theme.muted)
        Spacer(minLength: 1)
        Text(format.estimated.map { "≈ " + bytesLabel($0) } ?? "Unknown")
      }.lineLimit(1).minimumScaleFactor(0.77).font(Theme.font(12))
        .padding(.horizontal, 8).frame(height: 33)
        .foregroundStyle(selected ? Theme.success : Theme.text)
        .background(
          selected ? Theme.resolution : Color.clear, in: RoundedRectangle(cornerRadius: 8)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityValue(selected ? "Selected" : "Not selected")
  }
  private func duration(_ seconds: Int) -> String {
    if seconds >= 3600 {
      return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
  }
}
