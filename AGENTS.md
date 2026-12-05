# AGENTS.md — startim1

Directives for AI agents working on this repo. Read `README.md` first; details in `docs/`.

## Ground rules

1. **Never flash, erase or write a NAND partition** unless the owner explicitly asks for that exact write in
   the current conversation. The device has no public firmware; a bad write is unrecoverable.
2. `fastboot boot <img>` (RAM only) is the safe way to run code. It is supported by this LK (`Booting OKAY`).
   A Phase-0 run now asks the modem for a warm reset and comes back by itself; since `boot` holds Diana it returns
   to Diana, not Android. If the handset instead parks with a dark screen, hold Power ~10 s.
3. Root is per-boot and comes from CVE-2012-4220 (`/dev/diag`); the diag counter saturates at `0xffff` and
   only resets on reboot. Write halfwords in ascending value order, one boot per exploit run.
4. Never touch `boot`, `system`, `EFS2`, `MIBIB`, `AMSS`, `APPSBL`, `OEMSBL*`, `QCSBL`, `SIM_SECURE`.
   The only partition this project may ever write is `recovery` (7,340,032 B) — and only with the owner's go-ahead.
   `boot` was written once, on the owner's explicit instruction on 2026-12-05; that permission does not carry over.
5. The recovery's OTA signature check cannot be defeated with the AOSP test key. Do not retry it.
6. Wi-Fi and the LCD are **RAM-only on purpose** (`docs/08-wifi-and-panel.md`). Read-only mounts of `system` and
   `data` are fine; making either behaviour survive a reboot needs a rebuilt initramfs and a write, so ask.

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

Wi-Fi, RAM-only, re-run after every boot (prints the SSH address; the passphrase never lands in this repo):
```
SSID="<your SSID>" PSK="<your passphrase>" WIFI_IP=192.168.100.200 ./scripts/startim1-wifi.sh
```
It mounts `/system` read-only, loads `librasdioif.ko` then `ar6000.ko` — the AR6003 does not enumerate on `mmc1`
until that second `insmod` — starts `wpa_supplicant -D wext` with a config that has **no** `ctrl_interface` line
(any `ctrl_interface` crashes or fails here), switches power management off (132 ms → 2.3 ms), and pins the WLAN
host key by comparing it against the one already trusted on the cable.

Put a picture on the LCD — and keep it there:
```sh
dd of=/dev/fb0 bs=307200 count=3 < image-565.raw     # 320x480 RGB565 LE, 3 pages of 307,200 B
setsid sh -c 'exec > /dev/fb0 2>/dev/null < /dev/null; while :; do sleep 3600; done' &
```
Without the second line the panel goes dark: `msm_fb` runs `mipi_hx8357_lcd_off` when the last opener closes the
device, and `blank`, `state` and the backlight attribute all still read as if nothing happened.

## Where the truth is

* Device facts: `docs/01-device.md` (from `/proc/mtd`, `/proc/iomem`, `/proc/config.gz`, dmesg).
* Boot format: `docs/02-boot-chain.md` (page 2048, kernel `0x00208000`, tags `0x00200100`, ramdisk `0x04000000`).
* Kernel symbols: `kernel/kallsyms.txt`; image base `0xC0008000` in `firmware/Image.raw`.
* Root evidence: `docs/03-root-diary.md` (`uid=0(root) gid=0(root)` output included).
* The shell today: `ssh root@192.168.42.1` — Diana's dropbear on the RNDIS link, uid 0. Its host key is
  `SHA256:hEJpSwY/7zhlqD0XZhHEu1tX+PoY/NbuHd30gSSoY1A` (ed25519, measured 2026-12-05, and the same bytes answer on
  the Wi-Fi address, which is how a new interface gets trusted without `StrictHostKeyChecking=no`). `adb` sees nothing.
* Panel and Wi-Fi: `docs/08-wifi-and-panel.md` (framebuffer geometry, RGB565, the lcd-off-on-last-close rule;
  AR6003 module order, the three ways this `wpa_supplicant` dies, why the address is static and changes each boot).
