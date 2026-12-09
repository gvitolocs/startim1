#!/usr/bin/env bash
# Packs the ARMv7 Phase 0 kernel for the starTIM1 handset (Cellon, Qualcomm MSM7627A) as an Android boot image.
# Host only: it writes out/startim1/ and nothing else, and never talks to a device. Writing the result to the
# `recovery` MTD partition is a separate step that needs the owner's go-ahead for that session (decision D-007,
# task T-DEV-01), and is not something this script can prove: ECC-corrected reads from Linux work well enough to
# dump the flash (docs/04), but this vendor `msm_nand` programs the boot region with ECC its own read path rejects
# (docs/10 § 10.2) and carries no `MEMREADOOB`, so the parity bytes that would say why are out of reach (docs/10
# § 10.4). A Linux-side write therefore cannot be verified, which is why the write goes through LK fastboot.
# What a boot-region signature check would even enforce is unknown: APPSBL has never been readable (docs/02, docs/04).
#
# Layout, from what the device reports about itself — not surya's, whose mainline-U-Boot convention differs:
#   header v0, page size 2048 (Little Kernel's mkbootimg, where surya's ABL uses 4096-byte pages);
#   base 0x00200000, kernel +0x8000, tags +0x100, ramdisk +0x04000000: the handset's own /proc/iomem says
#     "System RAM = 00200000-0a6fffff", and 0x8000 is the TEXT_OFFSET kernel/armv7/src/arch/boot.S relocates to;
#   kernel  = the Phase 0 zImage (objcopy of the kernel/armv7 release binary). Nothing is appended to it: this
#             board has CONFIG_OF unset, so Little Kernel hands the kernel ATAGs and a device tree would be read
#             as garbage. The addresses above are what the ATAG list is built around.
#   ramdisk = none yet. The payload package (kernel Image + initramfs) belongs to Phase 1; until then the image
#             carries the Phase 0 test and nothing else, which is also why the size gate has so much room.
#
# Size gate: the produced image must fit the `recovery` partition — 7,340,032 bytes, 56 erase blocks of 131,072
# (crates/lucina-mtd). Three of them, on purpose: the limit is read from the partition table, the packer refuses
# an image that would run past it (BuildSpec::startim1_v0 caps it, crates/lucina-bootimg) and this script measures
# the file it wrote. --no-gate-test skips the fourth, which feeds the packer one byte too many and requires refusal.
#
# Usage: scripts/pack-startim1.sh [--check] [--no-gate-test]
#   --check         read the image back with lucina-bootimg and dd/od, and compare every header field and the
#                   kernel part with what went in;
#   --no-gate-test  do not prove that an oversized kernel is refused.
# Outputs: out/startim1/lucina-startim1.img, its parts and a sha256.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
check=0 gate=1
while [ $# -gt 0 ]; do
    case $1 in
        --check) check=1 ;;
        --no-gate-test) gate=0 ;;
        *) echo "usage: $0 [--check] [--no-gate-test]" >&2; exit 2 ;;
    esac
    shift
done

out="$root/out/startim1"
rm -rf "$out"
mkdir -p "$out"
cargo build --locked -q --release -p lucina-bootimg -p lucina-mtd
bi=./target/release/lucina-bootimg
mtd=./target/release/lucina-mtd

# The limit is a fact about the partition, so it is read from the partition table and not written here twice.
cap=$($mtd info recovery | awk '$1 == "size" { print $3 }')
[ -n "$cap" ] || { echo "pack-startim1: lucina-mtd gave no size for recovery" >&2; exit 1; }
[ "$cap" = 7340032 ] || { echo "pack-startim1: recovery is $cap bytes, the brief says 7340032" >&2; exit 1; }

(cd kernel/armv7 && cargo build --locked --release --quiet)
tools="$(rustc +nightly-2026-07-21 --print sysroot)/lib/rustlib/x86_64-unknown-linux-gnu/bin"
zimage="$out/lucina-armv7.zimage"
"$tools/llvm-objcopy" -O binary kernel/armv7/target/armv7a-none-eabi/release/lucina-armv7 "$zimage"

# The zImage header lucina-kexec and Little Kernel read: magic 0x016f2818 at 0x24, end - start = file size
# (the same checks scripts/qemu-armv7.sh makes before it boots the file).
magic=$(od -An -tx4 -j36 -N4 "$zimage" | tr -d ' ')
end=$(od -An -tu4 -j44 -N4 "$zimage" | tr -d ' ')
size=$(stat -c %s "$zimage")
if (( end > size && end - size < 8 )); then
    truncate -s "$end" "$zimage"
    size=$end
fi
[ "$magic" = "016f2818" ] || { echo "pack-startim1: zImage magic $magic, expected 016f2818" >&2; exit 1; }
[ "$end" = "$size" ] || { echo "pack-startim1: zImage end $end != size $size" >&2; exit 1; }
[ "$size" -le "$cap" ] || { echo "pack-startim1: the kernel alone is $size bytes, no image fits" >&2; exit 1; }

# ATAG_CMDLINE carries the board name because a wrong guess on this family is another handset, and because the
# Phase 0 kernel cannot print its choice (no console until Q-UART is settled).
cmdline="lucinaos.board=startim1 console=ttyMSM0"
img="$out/lucina-startim1.img"
$bi pack --startim1 --kernel "$zimage" --board startim1 --cmdline "$cmdline" -o "$img"
$bi info "$img" | tee "$out/info.txt"

size=$(stat -c %s "$img")
[ "$size" -le "$cap" ] || { echo "pack-startim1: $size bytes, larger than the $cap-byte recovery partition" >&2; exit 1; }
[ $((size % 2048)) -eq 0 ] || { echo "pack-startim1: $size bytes is not a whole number of 2048-byte pages" >&2; exit 1; }
sha256sum "$img" | tee "$out/lucina-startim1.img.sha256"

if [ "$gate" = 1 ]; then
    # The gate must refuse, not truncate: one byte past the last erase block would land in `flex`, which holds
    # firmware this port does not own.
    over="$out/oversize.bin"
    head -c $((cap - 2048 + 1)) /dev/zero > "$over"
    if $bi pack --startim1 --kernel "$over" -o "$out/oversize.img" > "$out/gate.txt" 2>&1; then
        echo "pack-startim1: the gate accepted an image larger than $cap bytes" >&2
        cat "$out/gate.txt" >&2
        exit 1
    fi
    grep -q "over the $cap-byte limit" "$out/gate.txt" || {
        echo "pack-startim1: the gate refused, but not as the size check:" >&2
        cat "$out/gate.txt" >&2
        exit 1
    }
    [ -e "$out/oversize.img" ] && { echo "pack-startim1: a refused image was still written" >&2; exit 1; }
    # The cap belongs to this board's partition: the same kernel packs when no limit is asked for.
    $bi pack --header-version 0 --pagesize 2048 --kernel "$over" -o "$out/uncapped.img" > /dev/null
    [ "$(stat -c %s "$out/uncapped.img")" -gt "$cap" ] || {
        echo "pack-startim1: uncapped, the same kernel should exceed $cap bytes" >&2
        exit 1
    }
    rm -f "$over" "$out/oversize.img" "$out/uncapped.img"
    echo "ok    gate: $((cap - 2048 + 1)) bytes of kernel are refused, the same kernel packs uncapped"
fi

[ "$check" = 1 ] || exit 0

# --check: the image is read back with the in-repo parser and raw tools only. The AOSP `unpack_bootimg.py` oracle
# (scripts/bootimg-oracle.sh) compares against upstream `mkbootimg`; it needs a pinned checkout and is separate.
fail=0
expect() { # label, extended regex expected in the info output
    if grep -qE -- "$2" "$out/info.txt"; then echo "ok    $1"; else echo "FAIL  $1: no line matching '$2'"; fail=1; fi
}
expect "header v0" "^header_version 0$"
expect "page size 2048" "^page_size +2048$"
expect "kernel load address" "load 0x00208000"
expect "tags load address" "^tags_addr +0x00200100$"
expect "no ramdisk" "^ramdisk +0 bytes @ file 0x[0-9a-f]+, load 0x00000000$"
expect "board name" '^board +"?startim1"?'
expect "cmdline" "lucinaos.board=startim1 console=ttyMSM0"

[ "$(od -An -tx1 -N8 "$img" | tr -d ' ')" = "414e44524f494421" ] && echo "ok    ANDROID! magic" || { echo "FAIL  ANDROID! magic"; fail=1; }
koff=$(awk '$1 == "kernel" { o = $6; sub(/,$/, "", o); print o; exit }' "$out/info.txt")
ksize=$(awk '$1 == "kernel" { print $2; exit }' "$out/info.txt")
koff=$((koff)) # dd takes decimal, and the info output prints the offset in hex
dd if="$img" of="$out/unpacked-kernel" bs=1 skip="$koff" count="$ksize" 2> /dev/null
if cmp -s "$out/unpacked-kernel" "$zimage"; then echo "ok    kernel part"; else echo "FAIL  kernel part differs from $zimage"; fail=1; fi
[ "$(stat -c %s "$out/unpacked-kernel")" = "$ksize" ] || { echo "FAIL  kernel part truncated"; fail=1; }
[ $((koff + ksize)) -le "$size" ] || { echo "FAIL  kernel part reaches past the file"; fail=1; }
exit $fail
