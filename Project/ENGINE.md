# Grabbit • Engine reference from Milestone 01

Swift 6 download engine and command-line harness for macOS 14+. This is a source distribution. For the new Mac interface, see README.md. This file covers the original engine tests. বাংলা নির্দেশনা START-HERE.txt ফাইলে আছে।

## Run on Mac

1. Extract the entire folder to a writable location. Use Apple developer tools with Swift 6.1 or newer. Run `swift --version` to check the active toolchain.
2. Open **CLI.command** in the extracted folder. It builds from local sources and launches an interactive download. Alternatively open Terminal in the project folder and run `/bin/bash CLI.command` after reviewing the script.
3. Paste a direct HTTP or HTTPS link. Check the proposed filename, type, reported length and destination. Enter **y** to save to Downloads. Use **Control+C** to pause a transfer. Open the launcher again and paste the same link to resume. If a restart is necessary, type **restart** only when you want to discard the existing partial.

Direct file responses can contain archives, PDFs, disk images, audio, video, software or other file types. No filename extension is required. A link that serves an HTML page, login form, HLS or DASH manifest usually needs a different workflow. Grabbit rejects known HTML page and playlist types. A server can mislabel its response. Only save files you may download under the site's terms. No browser login capture, DRM handling or automatic file execution.

## Terminal reference

Run from the extracted project directory. The following public text file is a small test.

```sh
swift build --product grabbit
BIN="$(swift build --show-bin-path)/grabbit"
"$BIN" inspect 'https://www.rfc-editor.org/rfc/rfc9110.txt'
"$BIN" get 'https://www.rfc-editor.org/rfc/rfc9110.txt' -o "$HOME/Downloads/Grabbit-test.txt" --connections 8
"$BIN" --help
```

- Pass a single dash in place of a URL to read it from standard input. This keeps signed links out of command arguments. The default interactive prompt echoes typed input in Terminal.
- The optional flags `--sha256 HEX` and `--md5 HEX` compare the finished bytes against an expected digest. Use SHA-256 for integrity. MD5 is only for matching legacy checksums. A failed check keeps the partial.
- Repeat the get command with the same output path to continue. For a renewed URL, keep the output path and add `--refresh --sha256 HEX` with a trusted original digest. The size and strong validator must still match. A digest saved in the original checkpoint is reused. Changed files require explicit `--restart` or a new output. Restart overwrites only the matching job's partial. Existing completed files are protected.
- Set `--connections` from 1 to 16. The default is 8. Small files may use fewer workers. `--limit` caps the file write budget in bytes per second. `--global-limit` applies across jobs within a single DownloadEngine instance. Separate CLI processes have separate limits. The library accepts a maximum concurrent job count, default three. The CLI submits one job per invocation.
- `--retries` defaults to four retries per request. `--allow-sleep` disables the macOS idle-sleep assertion. `--state DIRECTORY` selects a private database folder. Keep the same folder for resuming. The default is the user's Application Support/Grabbit/Engine directory.
- Optional GRABBIT_AUTHORIZATION, GRABBIT_COOKIE, GRABBIT_REFERER and GRABBIT_USER_AGENT environment values are read for one invocation. Use a trusted local environment, never a shared log. Do not provide private credentials to untrusted sites or plain HTTP. They are not persisted by Grabbit. Automatic Keychain access and credential management are deferred. Use the interactive flow for ordinary public URLs.
- Terminating the process stops network activity. Relaunch to continue. A single-stream server without a reliable byte validator may require starting again. Removing an interrupted partial manually leaves a stale job. In that case use another output name. Keep partial files private and unchanged.

## Implementation

| Module | Responsibility |
|---|---|
| Sources/GrabbitEngine | Actor for concurrency and host throttling, metadata inspection, serial URLSession delegates, locked interval ledger, bounded range windows, positional writes, retry and recovery |
| Sources/GrabbitSystem | Quarantine, exclusive rename, power assertion and streaming digest bridges. The Linux HTTPS bridge honors the configured CA file and suppresses proxy CONNECT headers. |
| Sources/GrabbitCLI | Interactive prompt, inspection, command-line options and signal cancellation |
| Sources/TransportProbe | Local-only URLSession concurrency probe with a 16 MiB test-size ceiling |
| Vendor/GRDB.swift | Pinned GRDB.swift 7.12.1 sources, SQLite shim, license and package manifest with the upstream test target omitted |

A one-byte probe checks the final resource, representation and range behavior. The engine uses a strong ETag or a qualifying Last-Modified date. Unknown lengths or weak identifiers use one stream. The ledger divides ranges and redistributes unfinished tails to idle workers, using remaining byte count as a proxy for finish time. Windows are limited to 4 MiB per worker, or 256 KiB with a rate limit. A single lock coordinates the handoff with positional writes. Each checkpoint flushes the partial first, then saves the interval map as a versioned SQLite job record. On recovery only durable intervals count. Fingerprints identify the destination and final URL. No URL strings, credentials or cookies are stored as job fields. Server validators are saved for resume.

Publication checks coverage, length and any requested digest, applies macOS quarantine and uses an exclusive same-volume rename. Avoid modifying the destination directory while downloading. A checksum is needed to detect independent content corruption that preserves the file length and identity.

## Verification and evidence

Open **Verify.command** with Python 3 and Apple developer tools installed, or run `/bin/bash Verify.command`. It builds, runs XCTest and the loopback integration suite, and measures overlapping requests and distinct client ports. The workflow in .github/workflows/test.yml is provided for macOS CI. It has not run here. For the optional disk-intensive test, leave at least 11 GiB free and run the following command after building.

```sh
python3 Tests/Integration/large.py "$(swift build --show-bin-path)/grabbit"
```

Original results from Debian x86_64 with Swift 6.4.3, debug build, 25 December 2026 are in Reports/M1.

| Check | Observed result |
|---|---|
| XCTest | 9 passed. Includes header injection, URL and filename handling, validators, offsets, gaps and overlap. |
| Integration | 28 passed. Includes redirects, dropped connections, no-range and close-delimited behavior, 429/503, checksum rejection, protected destinations, credential scope and renewed URLs. |
| Interruption | One SIGINT and two SIGKILL events on a nonrepeating 4 MiB fixture. The resumed file matched the independently calculated SHA-256. |
| Large file | 10,737,483,776 bytes verified. Sampled peak resident memory 108,624 KiB, approximately 106 MiB. This is a sampled measurement for a range-capable Linux loopback test. |
| Actual engine concurrency | For requested 1, 2, 4, 8 and 16 workers, the HTTP/1.1 server saw the same number of overlapping requests. The port count also includes the initial probe. |
| External HTTPS | A 502,941-byte RFC 9110 text file matched an independent curl download byte for byte. SHA-256 was 21c1cdce6ab0e5509b04d84a28000836c7a087cf786efe6f04877ebfff47232a. |

The initial large-file run showed excessive delegate buffering. It was stopped and the request window was bounded before the successful run. The separate transport comparison uses one URLSession and a subprocess per curl range. Its timings include startup costs and are noisy. In one repeat the single-session probe hit only 9 overlapping requests for 16 ports. The engine uses independent sessions and achieved 16 on HTTP/1.1. URLSession is the provisional Mac choice for native system integration. A Linux HTTPS run through the workspace proxy initially failed. The Linux-only libcurl transport completed the HTTPS check with certificate verification enabled.

## Review limits

- No macOS build or native execution was available. Verify the Apple-only quarantine, suspension, proxy, sleep assertion and exclusive rename code, both CPU architectures, and the interactive launcher on Mac. No signed binary or DMG is included.
- Still unmeasured are HTTP/2 and HTTP/3 multiplexing, Network.framework, actual reboot and volume ejection, disk-full fault injection, large single-stream memory, and the macOS performance comparison. Worker count is a ceiling, not a guaranteed speed increase.
- Retry backoff handles temporary loss. Exhaustion requires manual continuation. There is no persistent offline watcher, background daemon or scheduled queue in this milestone. A 416 during a transfer stops it. Rerunning probes again. A 200 in place of a resumed range is rejected. Unexpected responses preserve the partial.
- Progress uses structured Swift events and redacted terminal messages. Full OS logging, UI, Keychain profiles, automatic clipboard capture, video pages and playlists, browser extensions, FTP and distribution are pending.
- Developer tools with SQLite headers are required. Linux also needs system libcurl and OpenSSL development headers. The test host used system libcurl 8.14.1. The Mac target does not link libcurl or OpenSSL. GRDB emitted two upstream Sendable warnings during its initial Linux build.

## Dependency notices

GRDB.swift 7.12.1 is vendored under its MIT license in Vendor/GRDB.swift/LICENSE. The upstream archive SHA-256 is 99e9ca4cb3324364c02fef7f406f191321b46ae0222c81e9b05839203ec188ad. [Upstream release](https://github.com/groue/GRDB.swift/releases/tag/v7.12.1). SQLite is a system library in the public domain. Linux uses system [libcurl](https://curl.se/docs/copyright.html) under the curl license and [OpenSSL 3](https://www.openssl.org/source/license.html) under Apache 2.0. Apple frameworks and the Swift toolchain are supplied by the development environment. No third-party binary, fonts or media tools are bundled.
