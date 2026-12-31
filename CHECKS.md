# Checks for Grabbit 0.9.4 and iPhone 0.3

## Local results

- Swift on Linux ran 30 XCTest cases. 29 passed and the opt-in live video metadata check was skipped. Fixtures use generated data, video and silence.
- All 29 direct-file integration checks passed. A loopback server dropped a resumable 4 MiB file after 3,997,696 bytes (95.3125%). The next request began at this offset and the completed file matched the expected hash. The slow-worker test also checked that the ranges covered the whole file with no overlap.
- Media tests covered lower-bitrate Bengali original versus higher-bitrate English dub, two-track progress with a retry, MP4 creation, cancellation, absence of reliable size information, and restored history.
- Chromium rendered the 42 px logo on a synthetic page. Fade, pointer entry, click, copy, navigation and popup handling passed. Simulated extension events were checked for Chromium, Firefox and Safari.
- The shared phone transfer code accepted MPEG Layer III audio including an octet-stream response and rejected disguised MP4, an invalid ID3 tag, HTML and an incorrect response length. Apple UI sources passed Swift syntax parsing. Xcode project and plist files passed plist syntax checks.

- The phone MP3 writer encoded stereo silence at 192 kbps and 44.1 kHz on Linux. The duplicate filename and byte-for-byte MP3 copy checks passed. AVFoundation conversion still requires Apple hardware.

## Verification on Apple devices

Mac builds, the DMG, native UI, real Ardia, live websites, iOS signing, app installation, Photos, Files export and Shortcuts still require device testing. No signed installer is included. The live source of any specific pause cannot be established from local tests alone. A slow server or an expired link can still interrupt a download.
