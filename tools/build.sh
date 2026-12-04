#!/bin/sh
# Build the startim1 tools. Needs NDK r27 at $NDK and rustc with armv7-unknown-linux-musleabihf.
set -e
cd "$(dirname "$0")"
NDK=${NDK:-$HOME/Android/Sdk/ndk/27.0.12077973}
CC=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/armv7a-linux-androideabi21-clang
$CC -O1 -no-pie -o diagexp2 diagexp2.c
$CC -O1 -no-pie -o trigger trigger.c
$CC -O1 -no-pie -o restorem restorem.c
rustc -O -C strip=symbols --target armv7-unknown-linux-musleabihf \
    -C linker=arm-linux-gnueabihf-gcc dump.rs -o dump-rs
ls -l diagexp2 trigger restorem dump-rs
