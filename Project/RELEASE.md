# Mac packaging and updates

To publish an existing disk image, use the [manual release guide](../GITHUB.md). This package has no automated GitHub release workflow. The optional Sparkle path below is only for a separately configured update service.

This source bundle includes release automation. No Developer ID, notarization ticket, production feed, private signing material or prebuilt DMG is supplied. Use the local development path for personal testing.

## Personal build

Run the top-level Make-DMG.command on a Mac with macOS 14+, Xcode with Swift 6.1 or later and Apple Python 3.9 or later, and internet access. Allow several GB of working space. The app targets macOS 14 or later. The builder verifies pinned downloads, builds FFmpeg twice, bundles both runtimes and four libtorrent variants, checks the tools on the current CPU and mounts the finished image read-only for verification. This local test image is ad hoc signed. Gatekeeper may block it on another Mac.

For a separate Developer ID build without Sparkle, configure DEVELOPER_ID and NOTARY_PROFILE in your signing Mac's environment. After reviewing the dependencies and authorizing submission to Apple, run `/bin/bash Mac/Notarize.sh` from Project. It submits the signed app and DMG to Apple using your Keychain profile, checks for Accepted results and staples tickets. The result is in Project/Build. The normal Make-DMG.command never submits to Apple. No credentials are included. Test on a clean Mac and check redistribution terms for all binaries before distribution. Upstream tools that unpack native code may require separate release engineering for hardened runtime.

## Installation check

Mount the DMG on a separate Mac, drag Grabbit to Applications, eject the image and launch the installed copy. Try a direct file, permitted video, authorized test torrent and magnet. Test the Chrome helper from Tools → Browsers. Verify both architectures on real Macs without developer tools or an existing Grabbit profile.

## Distribution path for the maintainer

1. Use a trusted Mac with full Xcode, an installed Developer ID Application certificate and matching private key. Configure a notarytool Keychain profile. Review the [Apple distribution requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) before shipping.
2. Obtain the official [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) tools and review the [publisher documentation](https://sparkle-project.org/documentation/). Use generate_keys on the signing Mac to set up a signing identity once. Keep its private key in Keychain. Use a dedicated HTTPS feed on a server you control.
3. Set DEVELOPER_ID to the full Developer ID Application identity, NOTARY_PROFILE to the profile name, SPARKLE_BIN to the absolute directory containing generate_appcast, FEED_URL to the HTTPS feed ending in /appcast.xml, and ED_PUBLIC_KEY to the matching public key.
4. Bump both bundle versions for each new release. Run Verify.command and Verify-Extras.command. Check real windows, system permissions and the browser handoff. Run Mac/Release.sh when authorized to submit the app and image to Apple. The script enables the exact SwiftPM dependency, verifies linkage, signs nested components and the app with hardened runtime, submits and staples the app and disk image, and creates an appcast under Build/Publish.
5. Inspect the generated feed and signatures before publishing. Verify the previous signed build updates successfully against a staging feed. Publish reviewed image files first and appcast.xml last. No script deploys to the feed server. Credentials must never be stored in this source tree.

The signing path, Safari packaging, notarization, standalone bundle and Sparkle update flow still require real Mac validation. Recheck redistribution notices and license compliance for every external executable before release.
