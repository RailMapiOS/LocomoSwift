#!/bin/bash
# Builds the Swift part for Android, and puts it where Gradle looks for it.
#
# SWIFT: the swift command of a swift.org toolchain. The one of Xcode does not work.
# ANDROID_NDK_HOME: the NDK, by default version 30 in the Android SDK.
set -euo pipefail
cd "$(dirname "$0")"

if [ -z "${ANDROID_NDK_HOME:-}" ]; then
    for ndk in "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/ndk/30.*; do ANDROID_NDK_HOME="$ndk"; done
fi
export ANDROID_NDK_HOME
[ -d "$ANDROID_NDK_HOME" ] || { echo "error: no NDK in $ANDROID_NDK_HOME" >&2; exit 1; }

build=("${SWIFT:-swift}" build --package-path swift -c release --pkg-config-path swift/pkgconfig
    --swift-sdk aarch64-unknown-linux-android28 --static-swift-stdlib)
"${build[@]}"

out=app/src/main/jniLibs/arm64-v8a
mkdir -p "$out"
tools=$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*)
"$tools/bin/llvm-strip" -o "$out/libTripNative.so" "$("${build[@]}" --show-bin-path)/libTripNative.so"
cp "$tools/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$out/"
