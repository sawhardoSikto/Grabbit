# Standalone disk image

Use **Make-DMG.command** one directory above this project to create a local test image. See the top-level Bengali guide. The following development notes apply to building directly from source. The DMG includes its own video tools, Python, torrent bindings, browser host and extension files. For distribution see RELEASE.md.

# Grabbit Download Manager • 0.9.2

Developer notes for macOS 14 or later. For the installer see the [main README](../README.md). Read START-HERE.txt for Bengali instructions. This archive contains Swift source and a local app builder. No Mac binary, notarization or installer is included.

## Credits

| Contributor | Role |
| --- | --- |
| [Sawhardo Biswas Sikto](https://github.com/sawhardoSikto) | Developer |
| Shanto Deb Nath | UI/UX Designer |

## Full bundle

Run **START.command** in the extracted folder. It builds the app and reveals Browsers/Chromium for Ardia. The exact working Chromium button extension 0.8.3 is included. Leave an already working copy installed or load this one in its place. Keep whichever folder you load. Extra scripts are optional. See START-HERE.txt for Bengali instructions.

## Chrome quick setup

Run **Setup-Chrome.command** to build this app and register the Chrome host only. Then use **Load unpacked** on Browsers/Chromium. The script does not edit your browser preferences. Keep the extracted folder in place. For other browsers see Browsers/README.md.

## Build and launch

Extract the complete project to a writable folder. Use Apple developer tools with Swift 6.1 or newer and a macOS SDK. Run **Build-and-Open.command**. The first build needs internet access and several minutes. It compiles the vendored database library, downloads pinned yt-dlp and Deno releases and builds FFmpeg and FFprobe locally from verified source. The tools live in `~/Library/Application Support/Grabbit/Media/v4-{aarch64,x86_64}` for the current user and CPU. Run the launcher on each Mac, even for a universal app. The app checks all four executables against its bundled digest manifest on first media use. Rebuild if a helper changes. The launcher assembles an app, generates the Dock icon, includes the bundled typeface and notices, ad-hoc signs the app and launches **Build/Grabbit.app**. Subsequent launches can use that app directly. Old builds are moved to unique backup folders under Build. Close a running copy before rebuilding.

For a local build from Terminal, run these commands from the extracted project directory.

```sh
swift --version
/bin/bash Build-and-Open.command
```

To request a universal release-configuration development build, run `/bin/bash Build-and-Open.command --universal`. The builder verifies both slices with lipo. This path is prepared for macOS CI and has not run on the Linux development machine. The script uses local ad-hoc signing. It does not download a compiler, request administrator access or change security settings. CLI.command still launches the original terminal harness.

## Queues, planning and settings

Use **Options** for the default folder, concurrent job count, direct-file connection count, global file rate, clipboard suggestions on activation, notifications, login and completion behavior. The aggregate direct-file rate is set at launch. Per-file limits apply on the next start. Video and torrent transports are separate. Custom HTTPS headers are opt-in in Add URL. Click Apply and check again before starting. The initial metadata request uses ordinary headers. Saved URLs and configured headers for unfinished direct jobs use Keychain. Do not share them.

Assign the queue in Add URL or **Queues**. Priority runs first, followed by Standard, Scheduled while eligible and Low priority. Existing jobs keep their slots. Apply the new queue, then resume paused regular jobs. **Schedule** controls the Scheduled queue only. Start days use local time. Equal times span 24 hours. Overnight windows end on the following day. The scheduler checks every 15 seconds and on settings changes. Keep the app running and Mac awake. Manual Stop disarms scheduled work until Resume. Outside its window a scheduled job can appear paused. Finish actions affect the file/video queue and only open a folder, never a downloaded executable. Quit and Sleep are skipped while torrents run or await metadata.

## Torrents

The transfer list uses the same header, sidebar width, disk card, row selection, toolbar and status colors as Downloads. Sort by clicking column headers, select multiple transfers with the checkboxes, or double-click a row for Content. Space toggles the inspector for a single selection. Use More statuses and the category and tag menus for additional filters. The extension is unchanged.


Choose **Torrents** in the sidebar or press ⌘2. Press ⌘1 to return to downloads. To start, add a local .torrent or paste an exact magnet URI and request metadata. Select files and choose Start. Each job has a separate folder. Pause before changing selection. Limits are KiB/s with 0 for unlimited. Apply limits also updates the Keep seeding setting. Peer counts reflect connected peers. Only tracker hostnames appear. During transfers peers can see your IP and receive pieces. Sharing after completion is off by default. Obtain permission to download and share the content.

The local debug app uses the Apple developer Python at /usr/bin/python3 with a pinned PyPI wheel. On first use it downloads the matching wheel and checks SHA-256. The worker runs with isolated Python, uses private stdin/stdout and no HTTP control port. No magnet is written to history. The app stores a source-and-folder digest mapped to a random folder ID. The dashboard shows sortable transfer rows with progress and transfer rates, connected seeds and peers, ETA, filters and a movable detail divider. The bottom pane shows selected files, tracker hosts, session totals, rate controls, categories and tags. Stalled indicates 30 seconds without payload traffic outside verification. Labels support comma-separated tags.
 
Torrent history is saved under ~/Library/Application Support/Grabbit/torrent-history.json with titles, destination, selection, progress, rate limits and labels. The original input is saved in the login Keychain under com.grabbit.torrent.input. Records load without starting network activity. Click Resume to recheck and resume the saved selection, or Reconnect to review the metadata first. Keep the original .torrent file in place. To restore a pre-0.9 partial, re-add the same source with the original destination and select Recheck. Choosing New Folder leaves the earlier folder alone. Removal stops a session and keeps files. Limits include 16 MB of torrent metadata, up to 5,000 entries and no symlinks. Torrent jobs have their own full page and are independent of scheduled file queues.

## Other tools

- The disk card opens **Disk Cleaner**. It checks regular files in Grabbit history. It identifies stopped partials, files completed at least 90 days ago, and equal-size duplicates verified by SHA-256. Nothing is preselected. Confirm Trash explicitly. Keep at least one copy of important files.
- **Speed Test** invokes Apple's networkQuality on demand. This uses real network data. The Dock badge displays the mean progress of active jobs with a known size, or the count if none has a known size. The menu bar keeps the application available when its main window closes. Quit with ⌘Q.
- See [browser installation](Browsers/README.md) for the opt-in link senders. See [distribution](RELEASE.md) for Make-DMG.command, signing and Sparkle.
- Verify.command runs the Mac test suite. Verify-Extras.command checks native message framing, simulated browser events if Node is installed and synthetic local torrents with Python. It may download the pinned wheel.

## Video pages

1. Open Add URL with ⌘N. Paste a public Facebook Reel or another supported page. Known video sites go straight to the extractor. An HTML response or a streaming manifest can also trigger inspection. Try Video is available for other failed previews.
2. For playlists, choose one of up to 100 entries. Review the available formats, estimated sizes and destination. Audio only appears when a separate track exists. A remembered preference only preselects a matching option.
3. Choose Download. The app refreshes the source and checks the selected format. Separate streams are joined locally without transcoding. Wait for verification and Complete before opening the file.
4. Stop removes temporary video streams. Resume downloads the video from the beginning. Abrupt termination can leave hidden scratch folders at the destination.

Site changes, region restrictions and expired links can prevent extraction. Private, login-only, live and DRM streams are unsupported. Grabbit does not import browser cookies. Only save content you have permission to download. The CLI remains for direct files.

## Direct files and list controls

- Paste or type a direct HTTP(S) URL and click the download arrow. You can also drag a link into the window or use ⌘N. The sheet contacts the site to check metadata. Review the destination, optional SHA-256 and maximum connections. The default is eight. Change the save folder with **Change…**.
- Press **Stop** to preserve progress. **Resume** continues a compatible partial. Quitting pauses active jobs. Reopen the app and resume the chosen rows. A server that ignores byte ranges or lacks a strong validator can require a restart. Confirm **Restart** only if you wish to discard the partial. **Update Link** accepts a renewed URL. Continuing across a changed URL requires matching size, a strong matching validator and a trusted SHA-256.
- Select rows or use checkboxes, then use the toolbar, macOS menus or context menu. Sort using a column header. Drag a column edge to resize. Double-click a completed file to open it. Use Space for Quick Look or ⌘I for details and the most recent failure reason.
- **Remove from List** keeps files and forgets links. A partial retained this way can be revisited by adding the same link with the same destination. **Move to Trash** is a separate, confirmed operation. Stop a transfer before removing it. Existing files are never silently replaced.
- The sidebar filters by file type and completion. Search filters filenames. The speed reading is an aggregate of recent download progress in Mbps. Disk Space shows the volume of a selected destination or last-used folder. Use the refresh icon after external disk changes.

## Architecture

| Location | Purpose |
|---|---|
| Sources/GrabbitMac | SwiftUI window, panels, native menu commands, reusable AppKit table cells, macOS Keychain, Finder, sharing, disk status and Quick Look |
| Sources/GrabbitMedia | Video discovery, format selection, tool verification, process cancellation, merging and stream validation |
| Sources/GrabbitDesk | Shared observable view model, bounded simultaneous transfers, filtering, selection, actions, recovery, and versioned GRDB history |
| Sources/GrabbitEngine and GrabbitSystem | Swift transfer engine with platform-specific file, hashing, power and networking bridges |
| Mac | Bundle manifest, font and original vector-based icon builder |
| Tests | Engine, desktop workflow, native view and Python loopback tests |
| Reports | Current Linux results. M1 contains historical tests, including the large file run. |

The desktop history database is stored in ~/Library/Application Support/Grabbit/history.sqlite. It contains destination paths, transfer information and file identities. Download checkpoints are separate in the Engine subfolder. The desktop stores pending URLs, including any query strings, in the user's login Keychain. Completion or removal requests deletion of that Keychain entry. A new local build may require Keychain authorization again. Use Update Link if necessary. The CLI and UI share the default checkpoint directory. Only jobs added from the desktop appear in desktop history.

HTTP is supported for user-entered links, so the bundle permits arbitrary transport loads. Prefer HTTPS. For direct files the engine rejects HTTPS-to-HTTP redirects and strips sensitive headers across origins. The app does not start transfers from the clipboard by itself, auto-open completed files or send telemetry. Only save authorized content.

## Verification

On Mac, run **Verify.command** with Python 3, curl and Apple developer tools available. It builds the app target, runs Swift tests with a local fixture, checks the native table and sheet, then runs the transfer and connection tests. The view tests use a temporary directory and a test vault. They never read your saved links. To exercise the actual Keychain and Finder integrations manually, use the checklist below.

1. Enter https://www.rfc-editor.org/rfc/rfc9110.txt and save with a unique name. Check the size, use Quick Look and reveal it in Finder.
2. Choose a larger direct file with range support. Stop it, quit, reopen, resume and verify the result with the source's published SHA-256. Check that a changed file cannot resume silently.
3. Resize, hide and show the sidebar, search, sort and select several rows. Confirm that clearing history preserves an on-disk file. Test Trash only on a disposable download.
4. Paste a public video you own. Download one video format and one audio track if available. Check playback, pause behavior and the remembered preference. Compare the main window with the two reference frames on the target Mac.

**Observed in the Linux workspace** with Swift 6.4.3 and x86_64 Linux. The engine and desktop model compiled. 25 local XCTest cases and 28 direct-file integration checks passed. Linux loopback tests with libtorrent 2.1.3 and 2.0.11 transferred selected synthetic files using .torrent and magnet metadata. They checked pause, resume, recheck and seeding control. Browser host framing and JavaScript events used simulated browser calls. The Chromium overlay, 2-second fade, hover, copying and navigation passed on a synthetic video page. The Swift bridge test also covered category/tag search, history recovery, restoring selected files and missing-folder detection. In the prior video build one opt-in test inspected a public Facebook Reel and returned 1080p, 720p, SD, HD and M4A audio. This checked metadata only. The end-to-end media tests used synthetic patterns and silence on loopback, including separate audio and video streams, cancellation and queued jobs. Set GRABBIT_PROBE_URL to an authorized public video to enable the optional metadata check. No live YouTube, Instagram or TikTok transfers or Deno execution were tested. A separate connection sweep saw 1, 2, 4, 8 and 16 concurrent HTTP/1.1 requests at the corresponding settings, with matching SHA-256 for each run. The desktop test covered real loopback downloads, queue limits, pause, reconstructed model, resumed SHA-256, failure recovery, replacement link and list-only deletion. The 10,000-record test covers filtering and sorting of data. Apple-target syntax parsing passed for arm64 and x86_64.

**Pending Mac verification** includes native type checking, the helper installer, linking, app launch, UI tests, keyboard and accessibility behavior, the actual Keychain, Quick Look, Trash, proxy settings, display performance, power assertions, quarantine and universal output. The Mac workflows are provided but have not run here. No live Figma layer inspection was available. Colors follow the supplied screenshot tokens. Urbanist is an unconfirmed font choice. The window uses native left-side controls and system menus. Actual browser loading, Safari packaging, the Mac torrent wheels, launch at login, VoiceOver, notifications, speed testing, signing, disk images and publishing are untested on macOS.

## Dependencies

GRDB.swift 7.12.1 is included under its MIT license. See Vendor/GRDB.swift/LICENSE and ENGINE.md. Urbanist variable font is bundled with the SIL Open Font License 1.1 in Mac/Resources/OFL.txt. The [Google Fonts source](https://github.com/google/fonts/tree/main/ofl/urbanist) font blob is a867bdd9cbfb5a0cd30a7c5a06f0d71c3db62192. The license blob is 828d6f7cb00f110ebfeffb0bcf1fe43312f53d3f. See ENGINE.md for CLI usage and historical measurement limits.

The archive contains no third-party media executables. Mac/PrepareMedia.sh downloads the following from their upstream projects over HTTPS and checks the pinned SHA-256 values before use.

- [yt-dlp 2026.12.12](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12), macOS standalone build including [EJS](https://github.com/yt-dlp/yt-dlp/wiki/EJS). See [licensing for the GPLv3+ bundled binary](https://github.com/yt-dlp/yt-dlp#licensing).
- [Deno 2.9.10](https://github.com/denoland/deno/releases/tag/v2.9.10), MIT.
- [FFmpeg 8.1.4](https://ffmpeg.org/releases/ffmpeg-8.1.4.tar.xz), local file operations only. Mac/BuildFFmpeg.sh disables GPL, nonfree and version 3 components. See [LGPL terms](https://ffmpeg.org/legal.html).

Updates are manual. Review upstream releases and replace the matching URLs and hashes together in Mac/PrepareMedia.sh. For a clean installation after changing pins, move the current architecture's helper directory aside with Grabbit closed, then rebuild and run Verify.command. Review the licenses before redistributing binaries.

## Additional dependency notices

- [libtorrent](https://pypi.org/project/libtorrent/) under the BSD license. Torrent/wheels.json records exact file URLs and SHA-256 values. macOS 15+ uses 2.1.3, macOS 14 arm64 uses 2.0.15 and macOS 14 Intel uses 2.0.11 for matching CPython 3.9 through 3.13. The wheels include [OpenSSL](https://openssl-library.org/source/license/) under Apache 2.0 and use [Boost](https://www.boost.org/LICENSE_1_0.txt) under BSL 1.0. Review dependency updates regularly, especially for the older Mac wheels.
- [Sparkle](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE) under MIT and included third-party notices. Only the configured release build requests this package.
- Python uses the Python Software Foundation license. Apple frameworks and command line utilities are supplied by the system. The browser scripts are local code with no remote JavaScript. No private signing keys are included.
