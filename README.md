# startim1 — Olivetti StarTim 1 (Cellon, Qualcomm MSM7627A), reverse-engineering + root + LucinaOS port

Device: **Olivetti StarTim 1** (`ro.product.device=starTIM1`), sold by TIM Italy in 2013, built by Cellon.
SoC Qualcomm MSM7627A (Cortex-A5, ARMv7), 165 MB usable RAM, Android 2.3.6, kernel **2.6.38.6+** (gcc 4.4.3,
built 2013-06-08), NAND page 2048 / OOB 64 / erase 131072, 18 MTD partitions.

This repo is the full record of what was tried, what worked, the tools, the firmware images that could be
recovered, and the vendor kernel. It is written so that an AI agent (or a human) can pick it up cold.

**Status: root achieved; 10 of 18 partitions dumped and re-verified by SHA-256 (the 8 bootloader/modem ones are
unreadable from Linux); LucinaOS ARMv7 Phase 0 has been executed on the handset from RAM — 2026-12-05, it boots with
`fastboot boot` (no NAND write), enumerates as `283b:7627` at High speed and streamed its RAM console to the host
over USB bulk while it was still running: two runs, 5,035 and 5,083 bytes, 0 NULs. And as of 2026-12-05 18:18 the
handset boots **Diana** out of the flash with a root shell on the cable: `boot` and `recovery` were written, on the
owner's instruction, with the image that had just been proved by a RAM boot, and both read back on the device as
`203e1ed74f03fc154b478196df655bf61c1966da334057d779cd80c335986d07`; `adb devices` is empty because Android is no
longer what it boots into. Nothing else on the NAND was written, and our own kernel port still has no NAND, panel
or MSM UART driver.** As of 2026-12-05 19:36 the handset answers **SSH over Wi-Fi** as root, and the vendor
`msm_fb` under Diana takes an arbitrary picture on the LCD, not just a boot log — both are RAM-only and neither
survives a reboot; see `docs/08-wifi-and-panel.md` for the AR6003 bring-up, the three ways this vendor
`wpa_supplicant` crashes, and the reason a correct framebuffer write can still leave the glass dark. See
`docs/05-lucinaos.md` and, for the device-mode USB result and the write-back bug that hid it,
`docs/07-usb-bring-up.md`.

---

## TL;DR for an agent

1. Read `AGENTS.md`, then `docs/03-root-diary.md` (every route, with evidence) and `docs/04-dump.md`.
2. The only working root is **CVE-2012-4220** through `/dev/diag` (world-writable, `0666`):
   `DIAG_IOCTL_GET_DELAYED_RSP_ID` (ioctl 8) writes a 16-bit counter to an **arbitrary kernel address**.
   Source: `tools/diagexp2.c`. It overwrites `modprobe_path` (address `0xc0745ca4`, from the kernel symbol
   table) with a shell script, then triggers `request_module()` by exec'ing a file with an unknown binary
   format. The script runs as **uid 0**.
3. The counter is monotonic and **saturates at 0xffff**; it resets on reboot. Write all needed halfwords in
   **ascending value order**, all in one boot. Never loop past 0xffff.
4. To dump partitions, put `tools/dump.rs` in the root script (see `docs/04-dump.md`).
5. To boot LucinaOS: `scripts/pack-startim1.sh` builds a page-2048 Android boot image; `fastboot boot` it
   (RAM only — this LK answers `Booting OKAY`, so a Phase-0 cycle writes nothing and takes about a minute). The
   kernel's log comes back two ways: live over USB bulk from `283b:7627`, and afterwards out of
   `/proc/last_kmsg`. See `docs/05-lucinaos.md` and `docs/07-usb-bring-up.md`.
6. **Never flash anything.** The phone has no public firmware; `recovery` is the only partition this project
   may ever write, and only with an explicit owner go-ahead. Never issue `fastboot getvar` at this handset: it
   resets the USB stack and can brick the phone. A Phase-0 run now asks the modem for a warm reset and comes back
   on its own — into **Diana**, not Android, since `boot` holds our image. If it instead parks, hold Power.
7. There is a root shell today, and it is `ssh`, not `adb`: `ssh root@192.168.42.1` over the cable. Wi-Fi works
   but is not automatic — `SSID=... PSK=... ./scripts/startim1-wifi.sh` brings the AR6003 up in RAM and prints the
   address, which changes every boot (`docs/08-wifi-and-panel.md`). To put anything on the LCD, keep an fd on
   `/dev/fb0` open or `msm_fb` blanks the panel when your writer exits.

---

## What worked

### Root (persistent per boot, reproducible)

`/dev/diag` is `crw-rw-rw-`. The diag driver's `DIAG_IOCTL_GET_DELAYED_RSP_ID`:

```c
struct diagpkt_delay_params { void *rsp_ptr; int size; int *num_bytes_ptr; };
ioctl(fd, 8, &params);   // *(u16*)rsp_ptr = delayed_rsp_id++;  *(int*)num_bytes_ptr = 2;
```

There is no `access_ok()` on `rsp_ptr` — pass a **kernel address** and the driver writes 2 bytes of the
current counter there (little-endian halfword). Each call increments the counter by one.

The exploit writes the string `/data/local/tmp/r` over `modprobe_path` (`0xc0745ca4`, symbol `D modprobe_path`
from `/proc/kallsyms`, see `kernel/kallsyms.txt`), then exec's `/data/local/tmp/trig` whose first four bytes
are `ff ff ff ff`: no `binfmt` matches, the kernel calls `request_module("binfmt-ffff")`, which runs
`modprobe_path` as root. The script `/data/local/tmp/r` is the payload.

Verified on the device: `uid=0(root) gid=0(root)` (see `docs/03-root-diary.md`).

### Firmware recovered

| Partition | Size | Where |
|---|---|---|
| boot | 5,505,024 | `firmware/boot.bin` (kernel 0x35f3a4 @0x208000, ramdisk 0x275aa @0x1300000) |
| recovery | 7,340,032 | `firmware/recovery.bin` (kernel 0x35f3a4, ramdisk 0x63357) |
| system, userdata, cache, flex, splash, misc, kpanic, FOTA | — | dumped to the SD card, hashes in `firmware/MANIFEST.txt`; not committed (size/privacy, see `docs/04-dump.md`) |

The vendor kernel was extracted from `boot.bin`: `firmware/zImage` (3,535,780 B), decompressed to
`firmware/Image.raw` (7,844,076 B, raw ARM Image, load address **0xC0008000**), ramdisk
`firmware/ramdisk.cpio.gz`. `/proc/kallsyms` is in `kernel/kallsyms.txt`; `sys_setresuid` at `0xc00b4258`
maps to `Image.raw` offset `0xac258` — the mapping is verified.

### LucinaOS Phase 0 on the hardware

**Observed running, 2026-12-05.** `fastboot boot <bootimg>` → LK replies `Sending 'boot.img' (70 KB) OKAY
[0.019s]` / `Booting OKAY [0.004s]` and jumps to the kernel with `r0=0, r1=machtype 3351, r2=ATAG list`; the image
executes out of DRAM and **nothing is written to NAND**. The kernel's own first log lines are the proof it ran on
this silicon and not in QEMU:

```
LUCINA-STARTIM1-PHASE0-BEGIN
midr 0x410fc051 impl 0x41 arch 0xf part 0xc05 variant 0x0 rev 0x1
dram 0x00200000 load 0x00208000 tags 0x00200100
board Startim1
```

It then drives the USB device controller at `0xa0800000` itself, enumerates as `283b:7627` at **High speed**, reaches
`Phase::Configured`, and streams that console to the host over bulk IN — 5,035 and 5,083 bytes in two runs, byte-exact
against the same boot's `/proc/last_kmsg`, 0 NULs. The run ends with `PCOM_RESET_CHIP` and Android comes back on its
own. Full stage table, the write-back bug that made the first stream 87% empty, and what is still open:
`docs/07-usb-bring-up.md`. That kernel is still shell-less: it has no NAND driver, no panel driver and no MSM UART.
The shell this handset gives today comes from Diana — the vendor kernel with our initramfs — over RNDIS, from the
flash (`docs/05-lucinaos.md`), not from anything on this page.

The stock `boot.bin` (5.5 MB) is **rejected** by this LK with `incomplete bootimage` — small images boot fine; see
`docs/05-lucinaos.md`.

Diana on this handset is three things, inventoried with sizes, test counts and what each has actually done in
`docs/05-lucinaos.md` § *The Rust pieces*: the **ARMv7 kernel** (`kernel/armv7` — a 336-line assembly boot head
plus `mm`/`trap`/`ramcons`/`pcomm`/`hsusb`; the i.MX6 drivers and GIC/serial/timer are never entered on this board),
the **boot-image tooling** that substitutes for a bootloader config (`crates/lucina-bootimg` +
`scripts/pack-startim1.sh`, which tests its own size gate), and **minimal Diana userspace** (`userspace/crates/
lucina-init`, 113 host tests, `Board::Startim1` named only from the command line and starting an empty child list
— no NAND driver, no panel driver, no MSM UART yet). The userspace is not in the image: the packer emits a
zero-byte ramdisk until Phase 1.

What answers on the handset's USB bus today is **Diana, from the flash** — the shell is `uid=0(root)` on
`192.168.42.1` and `adb` sees nothing. The bare-metal Phase-0 kernel is what the USB console work runs, and it runs
from DRAM (`fastboot boot`), which is how it is tested without spending a write. The image that carries the shell —
`out/diana-startim1/lucina-diana.img`, 5,089,280 B, the stock vendor zImage with our 1,549,569-byte initramfs — is
in `recovery` **and** `boot` since 18:18 on 2026-12-05, verified by hashing the partitions from inside the running
system rather than by trusting `fastboot`'s `OKAY`; `docs/05-lucinaos.md` § *Why not just flash `recovery`?* is the
reasoning, including what the write settled about LK's signature checks.

### The LCD and the Wi-Fi (RAM-only, both)

Diana boots the **vendor** kernel, so the vendor drivers come with it, and two of them are now known well enough to
use. The panel is `msmfb30_80301` on `/dev/fb0`: 320x480, 16 bpp, `stride` 640, three pages of 307,200 bytes,
RGB565 little-endian (proved by decoding a read-back into legible text). The catch is that `msm_fb` runs
`mipi_hx8357_lcd_off` when the **last** opener closes the device: the pixels survive, the glass goes dark, and
neither `blank` nor `state` nor the backlight attribute says so. Hold an fd open and the picture stays up —
`boot-logs/lucina-lcd.png` is rendered from such a read-back.

The radio is an **AR6003 on `mmc1`** that does not enumerate until the vendor driver is loaded
(`librasdioif.ko`, then `ar6000.ko ifname=wlan0 fwpath=/system/wifi/ath6k/`); the card appears as a side effect of
the `insmod`. With that, plus a supplicant config that avoids the three things which crash this `wpa_supplicant`
build, plus a static address (dhcpcd is broken) and `iwconfig wlan0 power off` (132 ms → 2.3 ms round trip), the
handset answers `ssh root@<wlan>` as uid 0. `scripts/startim1-wifi.sh`, and `docs/08-wifi-and-panel.md` for the
measurements and the dead ends.
## What does NOT work (do not retry)

* **zergRush** (CVE-2011-3874): the vendor libsysutils has the fix; vold never crashes.
* **KingRoot leftovers** (`ku.sud`, `sutemp`, setuid root, `/system/xbin/su`): they need the
  `com.kingroot.kinguser` app for their UI socket; it is not installed, every call times out.
* **`/proc/pid/mem`** (CVE-2012-0056): writes return `EINVAL` even for `/proc/self/mem` — mem_write is disabled.
* **Recovery update.zip**: the stock recovery verifies whole-file signatures and rejects our AOSP-testkey
  package. Both the modern PKCS#7 footer and the correct 2.3 raw-RSA footer (256-byte signature + 6-byte
  footer, `sig_start/ff ff/comment_size`) were tried; both rejected. `tools/sign23.py` is the correct
  signer — the key is simply not trusted.
* **EDL / Sahara**: never enumerates; `fastboot oem edl` unknown; the `283b:2053` diag endpoint is read-dead.
* **`dhcpcd` on the handset** (vendor 4.0.15): exits immediately, prints nothing, takes no lease, even with a
  writable `/data/misc/dhcp`. Give `wlan0` a static address instead — `docs/08-wifi-and-panel.md`.
* **Changing the Wi-Fi MAC** (vendor AR6003 driver): `ifconfig wlan0 hw ether ...` is refused with
  `SIOCSIFHWADDR: Not supported`, and the driver randomises the address at every boot because `/data/misc/wifi/softmac`
  is unreadable on a read-only `/data`. Expect a new address per boot.
* **`iwpriv` on this driver**: none of the private ioctls its strings advertise are registered
  (`wlan0: no private ioctls`). Read state from `iwconfig` and `dmesg`.


## Layout

| Path | Contents |
|---|---|
| `AGENTS.md` | short directives for AI agents |
| `docs/01-device.md` | hardware facts: partitions, memory map, kernel config, devices |
| `docs/02-boot-chain.md` | LK facts from source: fastboot boot/flash, ATAGs, page size, unlock |
| `docs/03-root-diary.md` | every root route tried, with evidence and why each failed/worked |
| `docs/04-dump.md` | how the dump was taken, what is readable, the 8 unreadable partitions |
| `docs/05-lucinaos.md` | LucinaOS port: boot image format, Phase 0, next steps |
| `docs/06-drivers.md` | kernel/driver analysis: addresses, symbol map, Ghidra/objdump recipes |
| `docs/07-usb-bring-up.md` | USB device mode: the RAM-boot loop, stages S0–S4 on silicon, the write-back bug, what is still open |
| `docs/08-wifi-and-panel.md` | the LCD (geometry, RGB565, the panel-off-on-last-close trap) and the AR6003 Wi-Fi bring-up, with the measurements and the dead ends |
| `boot-logs/lucina-lcd.png` | the panel's contents, rendered from a `/dev/fb0` read-back over the WLAN — a render, not a photograph |
| `tools/` | root exploit, dumper, OTA signer, build script |
| `firmware/` | boot.bin, recovery.bin, zImage, Image.raw, ramdisk, MANIFEST, SHA256SUMS |
| `kernel/` | kallsyms.txt, symbol index |
| `scripts/` | LucinaOS boot image + packer, and the RAM-only Wi-Fi bring-up (`startim1-wifi.sh`) |

## Legal / provenance

Everything here was produced from the owner's own handset, by reading it. No third-party exploit binary was
shipped: `tools/diagexp2.c` is our own implementation of the publicly documented CVE-2012-4220 primitive
(advisory: CodeAurora multiple diag/kgsl issues; prior art: Hiroyuki Ikezoe's `break_setresuid`). The vendor
kernel and boot images are the owner's device firmware, published for interoperability and preservation.
