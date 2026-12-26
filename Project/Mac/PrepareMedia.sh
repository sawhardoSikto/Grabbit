#!/bin/bash
# Install verified tools in the current user's support directory, outside the signed app.
set -euo pipefail
umask 077
here="$(cd "$(dirname "$0")" && pwd)"
cd "$here"
case "$(/usr/bin/uname -m)" in
 arm64) arch=aarch64; deno_hash=ca251cc3a3e5372d6e3e45fe897f618b85b810996d23397d5c07c2581e7d0b85 ;;
 x86_64) arch=x86_64; deno_hash=23cf3f22b41bed39eb3b417f75420125241a6813f82d2e13c582b3d7da54f26c ;;
 *) echo "Unsupported processor"; exit 1 ;;
esac
base="$HOME/Library/Application Support/Grabbit/Media"
mkdir -p "$base"
dest="$base/v4-$arch"
yt_hash=1f5896e8d8f6a29c97ce1b9831923284cbe852d086a52b9d7286065e5bbed619
ff_hash=8155bdaf6640bfcec206d543a152832d1737a225eb64edf7d9e4f912f0f04bac
verify() {
    local actual
    actual="$(/usr/bin/shasum -a 256 "$1" | /usr/bin/awk '{ print $1 }')"
    [[ "$actual" == "$2" ]] || { echo "Checksum failed for $1"; return 1; }
}
fetch() {
    echo "Fetching $2"
    /usr/bin/curl --disable --fail --location --retry 3 --proto '=https' --proto-redir '=https' -o "$2" "$1"
    verify "$2" "$3"
}
if [[ -f "$dest/checksums" ]] && (cd "$dest" && verify yt-dlp "$yt_hash" && /usr/bin/shasum -a 256 -c checksums && cmp -s "$here/BuildFFmpeg.sh" BuildFFmpeg.sh); then
    cp "$dest/checksums" "$1"
    exit 0
fi
scratch="$(mktemp -d /tmp/grabbit-tools.XXXXXXXX)"
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
mkdir bin
fetch https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.12/yt-dlp_macos bin/yt-dlp "$yt_hash"
fetch "https://github.com/denoland/deno/releases/download/v2.9.10/deno-$arch-apple-darwin.zip" deno.zip "$deno_hash"
unzip -qo deno.zip deno -d bin
chmod 700 bin/deno bin/yt-dlp
fetch https://ffmpeg.org/releases/ffmpeg-8.1.4.tar.xz ffmpeg.tar.xz "$ff_hash"
tar xf ffmpeg.tar.xz
cp "$here/BuildFFmpeg.sh" bin/
echo "Building local FFmpeg and FFprobe. This can take several minutes."
(cd ffmpeg-8.1.4 && /bin/bash "$here/BuildFFmpeg.sh" "$scratch/bin") >build.log 2>&1 || { tail -40 build.log; exit 1; }
cp ffmpeg-8.1.4/COPYING.LGPLv2.1 bin/
cd bin
./yt-dlp --version
./deno --version
./ffmpeg -version
./ffprobe -version
/usr/bin/shasum -a 256 yt-dlp deno ffmpeg ffprobe > checksums
cd "$scratch"
if [[ -e "$dest" ]]; then mv "$dest" "$(mktemp -d "$base/previous.XXXXXXXX")/"; fi
mv bin "$dest"
cp "$dest/checksums" "$1"
