> Building from this ZIP? Run Make-DMG.command. The GitHub download points to the latest published build.

<h1 align="center">Grabbit Download Manager</h1>
<p align="center">
  <strong>Files, public videos and torrents in one Mac app</strong><br>
  <sub>v0.9.4　·　macOS 14+　·　Apple silicon and Intel　·　SwiftUI + AppKit</sub>
</p>
<p align="center">
  <a href="README.md">বাংলা</a>　·　<b>English</b>　·　<a href="#install">Install</a>　·　<a href="#features">Features</a>　·　<a href="#browser">Browser extension</a>
</p>

## [⬇ Download Grabbit for Mac][dmg]

**macOS 14 or newer** · Universal disk image · [All releases][releases]

**iPhone 0.3 preview** · [Setup](iPhone/START-HERE.txt) · [Photos, MP3 and Shortcuts](iPhone/README.md). Requires Xcode and iOS 17+. The DMG is for Mac only.

<a id="install"></a>
## Install

1. Use the download link above or select **Grabbit.dmg** under **Assets** in the [latest release][releases]. The source archives are for developers.
2. Open the DMG and drag **Grabbit.app** to **Applications**.
3. Eject the disk image. Open Grabbit from **Applications**.
4. Press **⌘N**, paste a direct file URL, review the name and folder, then choose **Download**.

The DMG bundles the video tools, Python, a torrent engine and the optional browser extension. You can use it without installing Xcode or a separate torrent client.

> [!NOTE]
> Check the release notes for signing and notarization details. If macOS cannot verify the app, keep your security protections enabled.

<a id="features"></a>
## Features

| Area | What you can do |
| --- | --- |
| Direct links | Download HTTP and HTTPS files, use parallel connections where supported, pause and resume compatible transfers, check SHA-256 |
| Public video | Review compatible MP4 resolutions on supported pages, merge separate streams locally |
| Torrents | Open torrent files or magnet links, choose files and track progress, seeds, peers, rates and ETA |
| Organization | Search, filter, select multiple transfers and manage categories and tags |
| Scheduling | Prioritize file downloads, set rate limits and schedule jobs while Grabbit is running and the Mac is awake |
| Mac tools | Preview finished files, reveal them in Finder, monitor disk usage, review duplicate files and run a speed test |

### Public video

Press **⌘N**, paste a supported public video URL and review the formats. Choose an MP4 resolution, confirm the folder and click **Download**. Wait for **Complete** before opening the result.

### First torrent

Press **⌘2**. Choose **Open .torrent** or paste a magnet link, review the folder and click **Add and choose files**. Wait for metadata, then check the files you want in **Content** and click **Start**. Pause before changing your selection. **Remove** leaves the files on disk.

Peers can see your IP and receive pieces during a transfer. Seeding after completion defaults to off. Only save and share material you have permission to use.

<a id="browser"></a>
## Changes in 0.9.4

Downloads that have separate video and audio tracks start both together. The audio menu prefers the original track when identified. Check the language before starting. Direct file transfers avoid re-requesting already assigned tails. The optional iPhone 0.2 project supports direct MP3 links.

## Optional browser extension

From the source ZIP, run **Setup-Extension.command** first and use the Chromium folder it reveals instead of step 1.

1. From the installed app, open **Tools → Browsers → Prepare Chrome extension**.
2. Visit `chrome://extensions`, enable **Developer mode** and click **Load unpacked**.
3. Select the entire **Chromium** folder shown in Finder. Keep it in place and reload your video tab.

The button on supported YouTube, Facebook and Vimeo pages fades after two seconds. Hover to bring it back. Ardia uses the same Chromium folder. See [other browsers and source installations](Project/Browsers/README.md).

## Shortcuts

| Keys | Action | Keys | Action |
| --- | --- | --- | --- |
| ⌘1 | Downloads | ⌘2 | Torrents |
| ⌘N | Add URL | ⌘F | Search |
| ⌘⇧O | Open torrent | ⌘⇧M | Add magnet |
| ⌘R | Resume | ⌘⇧P | Stop or pause |

## Troubleshooting

- **Download link unavailable** — Check [Releases][releases] for a published DMG. The link starts working after the first successful release.
- **Login page or missing video** — Use a direct link or a supported public page. Private, login-only and DRM-protected content is unsupported.
- **Download restarts** — Direct file recovery depends on the server. Stopped video jobs restart from the beginning.
- **Magnet waiting for metadata** — Check for available peers. Keep the original torrent file in place to restore a file-based transfer.
- **No video button** — Reload the tab or use the extension popup to copy the page link into Grabbit.

## Credits

| Contributor | Role |
| --- | --- |
| [Sawhardo Biswas Sikto](https://github.com/sawhardoSikto) | Developer |
| [Shanto Deb Nath](https://github.com/shanto-nath) | UI/UX Designer |

## For developers

[Manual release guide (বাংলা)](GITHUB.md) · [Source setup](Project/README.md) · [Engine](Project/ENGINE.md) · [Signing and distribution](Project/RELEASE.md) · [Dependency notices](Project/Mac/Notices) · [Test notes](CHECKS.md)

See the [iPhone project](iPhone/README.md) for the experimental share extension. Native app and installation tests require macOS.

[dmg]: https://github.com/sawhardoSikto/Grabbit/releases/latest/download/Grabbit.dmg
[releases]: https://github.com/sawhardoSikto/Grabbit/releases
