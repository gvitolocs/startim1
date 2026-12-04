# AGENTS.md — startim1

Directives for AI agents working on this repo. Read `README.md` first; details in `docs/`.

## Ground rules

1. **Never flash, erase or write a NAND partition** unless the owner explicitly asks for that exact write in
   the current conversation. The device has no public firmware; a bad write is unrecoverable.
2. `fastboot boot <img>` (RAM only) is the safe way to run code. It is supported by this LK (`Booting OKAY`).
   After a Phase-0 boot the phone is dark and parked: **hold Power ~10 s** to return to Android.
3. Root is per-boot and comes from CVE-2012-4220 (`/dev/diag`); the diag counter saturates at `0xffff` and
   only resets on reboot. Write halfwords in ascending value order, one boot per exploit run.
4. Never touch `boot`, `system`, `EFS2`, `MIBIB`, `AMSS`, `APPSBL`, `OEMSBL*`, `QCSBL`, `SIM_SECURE`.
   The only partition this project may ever write is `recovery` (7,340,032 B) — and only with the owner's go-ahead.
5. The recovery's OTA signature check cannot be defeated with the AOSP test key. Do not retry it.

## Quick recipes

Build the root exploit (host, NDK):
```
~/Android/Sdk/ndk/27.0.12077973/toolchains/llvm/prebuilt/linux-x86_64/bin/armv7a-linux-androideabi21-clang \
  -O1 -no-pie -o diagexp2 tools/diagexp2.c
adb push diagexp2 /data/local/tmp/ && adb shell chmod 755 /data/local/tmp/diagexp2
adb shell /data/local/tmp/diagexp2            # writes modprobe_path, triggers, runs /data/local/tmp/r as root
```
Then everything in `/data/local/tmp/r` runs as uid 0, e.g.:
```
#!/system/bin/sh
/data/local/tmp/dump-rs > /data/local/tmp/dump.log 2>&1
```
and trigger with `tools/trigger.c` (execs a `ff ff ff ff` file).

Dump the NAND (as root): `tools/dump.rs` → `rustc --target armv7-unknown-linux-musleabihf -C linker=arm-linux-gnueabihf-gcc`.

Build and boot LucinaOS Phase 0: `scripts/pack-startim1.sh`, then
`adb reboot bootloader && fastboot boot out/startim1/lucina-startim1.img`.

## Where the truth is

* Device facts: `docs/01-device.md` (from `/proc/mtd`, `/proc/iomem`, `/proc/config.gz`, dmesg).
* Boot format: `docs/02-boot-chain.md` (page 2048, kernel `0x00208000`, tags `0x00200100`, ramdisk `0x04000000`).
* Kernel symbols: `kernel/kallsyms.txt`; image base `0xC0008000` in `firmware/Image.raw`.
* Root evidence: `docs/03-root-diary.md` (`uid=0(root) gid=0(root)` output included).
