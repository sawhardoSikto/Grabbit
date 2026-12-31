# Sourced by Project/Make-DMG.command. All selection is scoped to this build.
# Use a real target toolchain, never the existence of an Xcode.app directory alone.
grabbit_toolchain_probe() (
  set -e
  export DEVELOPER_DIR="$1"
  local sw sdk v utility
  sw="$(/usr/bin/xcrun --find swift)" || return 1
  [[ -x "$sw" ]] || return 1
  v="$("$sw" --version 2>&1)" || { echo "$v"; return 1; }
  echo "$v"
  if ! printf '%s\n' "$v" | awk '/Swift version [0-9]+[.][0-9]+/ {
    sub(/^.*Swift version /,""); split($0,n,/[.]/); if (n[1]+0>6 || (n[1]+0==6 && n[2]+0>=1)) ok=1
  } END {exit !ok}'; then
    echo 'Need Swift 6.1 or newer.'
    return 1
  fi
  sdk="$(/usr/bin/xcrun --sdk macosx --show-sdk-path)" || return 1
  [[ -d "$sdk" ]] || { echo "macOS SDK directory missing: $sdk"; return 1; }
  for utility in lipo clang swiftc make; do
    /usr/bin/xcrun --sdk macosx --find "$utility" >/dev/null || return 1
  done
  "$sw" package --version >/dev/null || return 1
  echo "macOS SDK: $sdk"
)
grabbit_select_tools() {
  local dir selected tried
  selected="$(/usr/bin/xcode-select -p 2>/dev/null || true)"
  tried='|'
  for dir in "${DEVELOPER_DIR:-}" "$selected" /Applications/Xcode.app/Contents/Developer /Library/Developer/CommandLineTools /Applications/Xcode*.app/Contents/Developer; do
    [[ -n "$dir" && -d "$dir" ]] || continue
    case "$tried" in *"|$dir|"*) continue ;; esac
    tried="$tried$dir|"
    echo "Checking Apple tools in $dir"
    if grabbit_toolchain_probe "$dir"; then
      export DEVELOPER_DIR="$dir"
      echo "Using Apple tools in $dir"
      return 0
    fi
  done
  echo 'STOP [Swift/SDK]: No working Swift 6.1+ toolchain and macOS SDK found.'
  echo 'Open Xcode once to complete its setup. If you only use Command Line Tools, check xcode-select --install and Software Update.'
  return 1
}
grabbit_python_probe() {
  "$1" -I -B -c 'import sys,hashlib,json,platform,plistlib,tarfile,zipfile,shutil,tempfile,subprocess,zlib
print("Python", sys.version.split()[0], sys.executable)
sys.exit(0 if sys.version_info >= (3,9) else 1)'
}
grabbit_runtime_for_build() (
  set -e
  local arch url sha cache scratch checksum
  case "$(uname -m)" in
    arm64) arch=aarch64 ;;
    x86_64) arch=x86_64 ;;
    *) echo 'STOP [Python]: Unsupported Mac architecture.'; exit 1 ;;
  esac
  url="$(/usr/bin/plutil -extract "$arch.0" raw Mac/python.json)"
  sha="$(/usr/bin/plutil -extract "$arch.1" raw Mac/python.json)"
  [[ "$url" == https://github.com/astral-sh/python-build-standalone/releases/download/* && "$sha" =~ ^[a-f0-9]{64}$ ]] || { echo 'STOP [Python]: Invalid runtime metadata.'; exit 1; }
  cache="$PWD/Build/Cache"
  mkdir -p "$cache"
  scratch="$(mktemp -d "$PWD/Build/python-tmp.XXXXXXXX")"
  trap 'rm -rf "$scratch"' EXIT
  checksum=''
  if [[ -f "$cache/$sha" ]]; then
    checksum="$(/usr/bin/shasum -a 256 "$cache/$sha" | awk '{print $1}')"
  fi
  if [[ "$checksum" != "$sha" ]]; then
    echo 'Using the same verified Python 3.12 archive required for the app. No system installation.'
    /usr/bin/curl --disable --fail --show-error --location --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 25 --max-time 900 -o "$scratch/runtime.tar.gz" "$url"
    checksum="$(/usr/bin/shasum -a 256 "$scratch/runtime.tar.gz" | awk '{print $1}')"
    [[ "$checksum" == "$sha" ]] || { echo 'STOP [Python]: Runtime checksum mismatch.'; exit 1; }
    mv "$scratch/runtime.tar.gz" "$cache/$sha"
  fi
  mkdir "$scratch/unpack"
  /usr/bin/tar -xzf "$cache/$sha" -C "$scratch/unpack"
  grabbit_python_probe "$scratch/unpack/python/bin/python3.12"
  mv "$scratch/unpack/python" "$GRABBIT_PY_HOME/runtime"
)
grabbit_select_python() {
  local candidate
  for candidate in "${GRABBIT_PYTHON:-}" /usr/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3 /Library/Frameworks/Python.framework/Versions/Current/bin/python3 "$(command -v python3 || true)" /opt/homebrew/opt/python@*/bin/python3.* /usr/local/opt/python@*/bin/python3.*; do
    [[ "$candidate" == /* && -f "$candidate" && -x "$candidate" && "$candidate" != *-config ]] || continue
    echo "Checking $candidate"
    if grabbit_python_probe "$candidate"; then
      export GRABBIT_PYTHON="$candidate"
      return 0
    fi
  done
  echo 'No working local Python 3.9+. Trying the project runtime.'
  mkdir -p Build
  GRABBIT_PY_HOME="$(mktemp -d "$PWD/Build/builder-python.XXXXXXXX")"
  trap 'rm -rf "$GRABBIT_PY_HOME"' EXIT
  grabbit_runtime_for_build
  export GRABBIT_PYTHON="$GRABBIT_PY_HOME/runtime/bin/python3.12"
  grabbit_python_probe "$GRABBIT_PYTHON"
}
