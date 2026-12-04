# startim1 — Olivetti StarTim 1 (Cellon, Qualcomm MSM7627A), reverse-engineering + root + LucinaOS port

Device: **Olivetti StarTim 1** (`ro.product.device=starTIM1`), sold by TIM Italy in 2013, built by Cellon.
SoC Qualcomm MSM7627A (Cortex-A5, ARMv7), 165 MB usable RAM, Android 2.3.6, kernel **2.6.38.6+** (gcc 4.4.3,
built 2013-06-08), NAND page 2048 / OOB 64 / erase 131072, 18 MTD partitions.

This repo is the full record of what was tried, what worked, the tools, the firmware images that could be
recovered, and the vendor kernel. It is written so that an AI agent (or a human) can pick it up cold.

**Status: root achieved; 10 of 18 partitions dumped and re-verified by SHA-256 (the 8 bootloader/modem ones are
unreadable from Linux); LucinaOS ARMv7 Phase 0 has never been observed to execute on the handset — a DRAM-base
fault in the relocation code made any boot impossible, fixed 2026-12-04, and the vendor kernel's
reboot-persistent RAM console at physical `0x0a700000` is the route to a first real signal. Nothing has ever been
flashed.** See `docs/05-lucinaos.md`.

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
   (RAM only). See `docs/05-lucinaos.md`.
6. **Never flash anything.** The phone has no public firmware; `recovery` is the only partition this project
   may ever write, and only with an explicit owner go-ahead. Recovery from a parked RAM boot: hold Power.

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

`fastboot boot scripts/lucina-startim1.img` → LK replies **`Booting OKAY`**, jumps to the kernel with
`r0=0, r1=machtype 3351, r2=ATAG list`. Nothing is written to NAND. The Phase 0 kernel parks with IRQs
masked (no console yet), so the phone stays dark until Power is held. The stock `boot.bin` (5.5 MB) is
**rejected** by this LK with `incomplete bootimage` — small images boot fine; see `docs/05-lucinaos.md`.

Diana on this handset is three things, inventoried with sizes, test counts and what each has actually done in
`docs/05-lucinaos.md` § *The Rust pieces*: the **ARMv7 kernel** (`kernel/armv7` — a 304-line assembly boot head
plus `mm`/`trap`/`ramcons`; the i.MX6 drivers and GIC/serial/timer are never entered on this board), the
**boot-image tooling** that substitutes for a bootloader config (`crates/lucina-bootimg` +
`scripts/pack-startim1.sh`, which tests its own size gate), and **minimal Diana userspace** (`userspace/crates/
lucina-init`, 113 host tests, `Board::Startim1` named only from the command line and starting an empty child list
— no NAND driver, no panel driver, no MSM UART yet). The userspace is not in the image: the packer emits a
zero-byte ramdisk until Phase 1.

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
| `tools/` | root exploit, dumper, OTA signer, build script |
| `firmware/` | boot.bin, recovery.bin, zImage, Image.raw, ramdisk, MANIFEST, SHA256SUMS |
| `kernel/` | kallsyms.txt, symbol index |
| `scripts/` | LucinaOS boot image + packer |

## Legal / provenance

Everything here was produced from the owner's own handset, by reading it. No third-party exploit binary was
shipped: `tools/diagexp2.c` is our own implementation of the publicly documented CVE-2012-4220 primitive
(advisory: CodeAurora multiple diag/kgsl issues; prior art: Hiroyuki Ikezoe's `break_setresuid`). The vendor
kernel and boot images are the owner's device firmware, published for interoperability and preservation.
