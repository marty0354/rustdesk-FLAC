#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo 'Requires macOS'; exit 1; }
case "$(uname -m)" in
  arm64) host_triplet=arm64-osx; rust_host=aarch64-apple-darwin ;;
  x86_64) host_triplet=x64-osx; rust_host=x86_64-apple-darwin ;;
  *) echo 'Unsupported build host'; exit 1 ;;
esac
# Do not silently substitute a mismatched protocol submodule.
if [[ ! -f libs/hbb_common/Cargo.toml ]]; then
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && git ls-files --stage libs/hbb_common | grep -q '^160000 '; then
    git submodule update --init --recursive libs/hbb_common
  elif [[ -n ${HBB_COMMON_REV:-} ]]; then
    git clone https://github.com/rustdesk/hbb_common libs/hbb_common
    git -C libs/hbb_common checkout "$HBB_COMMON_REV"
    git -C libs/hbb_common submodule update --init --recursive
  else
    echo 'Missing hbb_common. Set HBB_COMMON_REV to the original repository submodule commit, or restore its contents.'; exit 2
  fi
fi
if git ls-files --stage libs/hbb_common | grep -q '^160000 '; then
  [[ $(git -C libs/hbb_common rev-parse HEAD) == $(git rev-parse HEAD:libs/hbb_common) ]] || { echo "Wrong hbb_common revision"; exit 2; }
fi
export PATH="$HOME/.cargo/bin:$PATH"
export RUSTUP_TOOLCHAIN=1.100.1 MACOSX_DEPLOYMENT_TARGET=12.0
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain "$RUSTUP_TOOLCHAIN"
fi
rustup toolchain install "$RUSTUP_TOOLCHAIN" --profile minimal --no-self-update
rustc -vV
rustc -vV | grep -Fx "host: $rust_host"
rustup target add aarch64-apple-darwin
cargo --version
plutil -lint mini/Info.plist
clang -arch arm64 -fobjc-arc -fblocks -fsyntax-only mini/main.m
cargo metadata --locked --format-version 1 --features mini --filter-platform aarch64-apple-darwin >/dev/null
export VCPKG_ROOT=${VCPKG_ROOT:-$HOME/vcpkg-mini}
export VCPKG_DEFAULT_TRIPLET=arm64-osx VCPKG_DEFAULT_HOST_TRIPLET="$host_triplet"
mkdir -p "$HOME/.cache/vcpkg/archives" "$HOME/.cache/vcpkg/downloads"
export VCPKG_DOWNLOADS="$HOME/.cache/vcpkg/downloads"
export VCPKG_BINARY_SOURCES="clear;files,$HOME/.cache/vcpkg/archives,readwrite"
if [[ ! -x $VCPKG_ROOT/vcpkg ]]; then
  git clone https://github.com/microsoft/vcpkg "$VCPKG_ROOT"
  git -C "$VCPKG_ROOT" checkout 9e593bb18ea69cc5095e012465dcd675a822ed0d
  "$VCPKG_ROOT/bootstrap-vcpkg.sh" -disableMetrics
fi
# Explicit classic mode: no full upstream FFmpeg manifest; v1 uses software decoding.
"$VCPKG_ROOT/vcpkg" install --classic --triplet arm64-osx --host-triplet "$host_triplet" libvpx aom libyuv opus libjpeg-turbo
export VCPKG_INSTALLED_ROOT="$VCPKG_ROOT/installed"
cargo build --locked --release --lib --target aarch64-apple-darwin --features mini
APP="$PWD/mini-out/RustDesk Mini.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks"
cp target/aarch64-apple-darwin/release/liblibrustdesk.dylib "$APP/Contents/Frameworks/librustdesk.dylib"
install_name_tool -id @rpath/librustdesk.dylib "$APP/Contents/Frameworks/librustdesk.dylib"
clang -arch arm64 -fobjc-arc -fblocks -O2 mini/main.m -framework Cocoa -framework QuartzCore -framework CoreGraphics -L"$APP/Contents/Frameworks" -lrustdesk -Wl,-rpath,@executable_path/../Frameworks -o "$APP/Contents/MacOS/RustDeskMini"
cp mini/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP/Contents/Frameworks/librustdesk.dylib"
codesign --force --sign - "$APP"
file "$APP/Contents/MacOS/RustDeskMini" "$APP/Contents/Frameworks/librustdesk.dylib"
codesign --verify --deep --strict "$APP"
for bin in "$APP/Contents/MacOS/RustDeskMini" "$APP/Contents/Frameworks/librustdesk.dylib"; do
  [[ $(lipo -archs "$bin") == arm64 ]]
  otool -L "$bin"
  otool -L "$bin" | awk 'NR > 1 && $1 !~ /^\/System\/Library\// && $1 !~ /^\/usr\/lib\// && $1 != "@rpath/librustdesk.dylib" {print "Unexpected dependency", $1; exit 1}'
done
if [[ $rust_host == aarch64-apple-darwin ]]; then
  "$APP/Contents/MacOS/RustDeskMini" --smoke-test
else
  echo "Cross-compiled for ARM64. App launch requires an Apple Silicon Mac."
fi
(cd mini-out && ditto -c -k --keepParent 'RustDesk Mini.app' RustDesk-Mini-arm64.zip)
