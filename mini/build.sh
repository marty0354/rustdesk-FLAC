#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] || { echo 'Requires Apple Silicon macOS'; exit 1; }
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
export VCPKG_ROOT=${VCPKG_ROOT:-$HOME/vcpkg-mini}
export VCPKG_DEFAULT_TRIPLET=arm64-osx VCPKG_DEFAULT_HOST_TRIPLET=arm64-osx
export VCPKG_BINARY_SOURCES=${VCPKG_BINARY_SOURCES:-default,readwrite}
if [[ ! -x $VCPKG_ROOT/vcpkg ]]; then
  git clone https://github.com/microsoft/vcpkg "$VCPKG_ROOT"
  git -C "$VCPKG_ROOT" checkout 9e593bb18ea69cc5095e012465dcd675a822ed0d
  "$VCPKG_ROOT/bootstrap-vcpkg.sh" -disableMetrics
fi
# Explicit classic mode: no full upstream FFmpeg manifest; v1 uses software decoding.
"$VCPKG_ROOT/vcpkg" install --classic --triplet arm64-osx --host-triplet arm64-osx libvpx aom libyuv opus libjpeg-turbo
export VCPKG_INSTALLED_ROOT="$VCPKG_ROOT/installed"
export PATH="$HOME/.cargo/bin:$PATH"
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
fi
export PATH="$HOME/.cargo/bin:$PATH"
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
fi
rustup target add aarch64-apple-darwin
cargo build --locked --release --lib --target aarch64-apple-darwin --features mini
APP="$PWD/mini-out/RustDesk Mini.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks"
cp target/aarch64-apple-darwin/release/liblibrustdesk.dylib "$APP/Contents/Frameworks/"
install_name_tool -id @rpath/librustdesk.dylib "$APP/Contents/Frameworks/librustdesk.dylib"
clang -arch arm64 -fobjc-arc -fblocks -O2 mini/main.m -framework Cocoa -framework QuartzCore -framework CoreGraphics -L"$APP/Contents/Frameworks" -lrustdesk -Wl,-rpath,@executable_path/../Frameworks -o "$APP/Contents/MacOS/RustDeskMini"
cp mini/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP/Contents/Frameworks/librustdesk.dylib"
codesign --force --sign - "$APP"
file "$APP/Contents/MacOS/RustDeskMini" "$APP/Contents/Frameworks/librustdesk.dylib"
(cd mini-out && ditto -c -k --keepParent 'RustDesk Mini.app' RustDesk-Mini-arm64.zip)
