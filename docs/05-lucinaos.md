# 05 — LucinaOS on the StarTim 1

## Where this stands

**Phase 0 executes on the handset. Confirmed 2026-12-05**, and not by `Booting OKAY`: the kernel wrote its own log
and it came back twice — once over USB bulk from a controller this port drives, once out of
`/proc/last_kmsg` after the run asked the modem for a warm reset (`last_kmsg-ram-usb21.txt`):

```
LUCINA-STARTIM1-PHASE0-BEGIN
midr 0x410fc051 impl 0x41 arch 0xf part 0xc05 variant 0x0 rev 0x1
dram 0x00200000 load 0x00208000 tags 0x00200100
board Startim1
atag_mem 1 bank, as reported
linear 512 MiB from dram, covers console true
check mmu ok
check trap ok
```

`midr` part `0xc05` is the Cortex-A5 this SoC reports, and `board Startim1` is the branch that only that
identification selects: the ATAG handoff, the short-descriptor MMU, the vector table and the exception path are now
**observed on this device**, not merely established in QEMU and on paper. `scripts/lucina-startim1.img` remains the
committed pre-fix image and is known not to boot here. What ran on the handset was 71,680 B,
`9d6b3eaa1100251cd7be3db0662668ae4b18b4fd82e6e23178628e79ca093026`: printed as a prefix by both run logs at run time
and confirmed with `sha256sum` on 2026-12-05, before the port worktree rebuilt that path to a newer build
(`a4165d1c071f917c…`) that has **not** been booted on the handset. The stages, the tooling and the still-open USB
questions are in `docs/07-usb-bring-up.md`.

That the boot ever reached a log line is itself a result: as of 2026-12-04 the ARMv7 relocation code derived the DRAM
base in a way that is false on this handset, so the then-committed image could not have booted (see *The Phase 0 boot
fault*).

The Rust port lives in the LucinaOS repo (`kernel/armv7`, `crates/lucina-atag`, `crates/lucina-mtd`,
`crates/lucina-bootimg`, `crates/lucina-ramcons`, `crates/lucina-hsusb`, `scripts/pack-startim1.sh`), worktree
`startim1-port`.

## Boot image

* Android boot image, header v0, **page 2048**, `base 0x00200000`.
* kernel `0x00208000`, tags `0x00200100`, ramdisk `0x04000000`, cmdline `lucinaos.board=startim1 console=ttyMSM0`.
* Size gate: the produced image must fit `recovery` (7,340,032 B). The Phase-0 image that ran on the handset
  2026-12-05 is 71,680 B (kernel 67,768 B, ramdisk 0).
* `scripts/pack-startim1.sh` builds `out/startim1/lucina-startim1.img` (an older, pre-fix copy is committed here as
  `scripts/lucina-startim1.img` and is known not to boot).

```
adb reboot bootloader          # LK fastboot, 18d1:d00d
fastboot boot out/startim1/lucina-startim1.img   # -> "Booting OKAY", runs from RAM, nothing written
# the run logs over USB, then asks for a warm reset and returns to Android by itself
```

`fastboot getvar` is **not** issued at this handset: it resets the USB stack and can brick the phone, so the boot
loader's presence is checked on the bus (`lsusb` for `18d1:d00d`). Hold Power ~10 s only if a run parks without
resetting. The loop is scripted as `scripts/startim1-ram-cycle.sh` in the port worktree; one cycle, cable to cable,
is 68–69 s as measured in `docs/07-usb-bring-up.md`.

## The Rust pieces, and what each has actually done

Four separate things are in play, and they have different evidence behind them. Since 2026-12-05 the kernel and the
two crates its handset branch pulls in (`lucina-ramcons`, `lucina-hsusb`) **have run on the handset**; the boot-image
tooling is host-side and its output is what got booted; the userspace has never been inside an image that reached
this device.

### The kernel — `kernel/armv7` (Diana's ARMv7 port)

The boot head is hand-written ARM assembly (`src/arch/boot.S`, 336 lines), because there is no Rust way to turn an
MMU on. In order it: stays in SVC with IRQ and FIQ masked; turns MMU/D-cache/I-cache off and invalidates I-cache,
BTB and TLB (the previous kernel may have left state); takes the **DRAM base as the load address rounded down to
a 1 MiB section** (see *The Phase 0 boot fault*); relocates to `DRAM + 0x8000`, going through a scratch copy at
`DRAM + 32 MiB` if the copy would overwrite itself; zeroes `.bss` (which holds the boot page table); builds a
short-descriptor L1 — 16 MiB identity map, a 512 MiB linear map whose first 16 MiB is normal and next 16 MiB is
non-cacheable DMA, and a 64 MiB device window at `0xF0000000`; loads TTBR0 and DACR; invalidates by set/way;
enables M/C/Z/I; sets VBAR to our vector table; calls `kernel_main(dtb, dram, load)`.

The Rust side, counted at the commit that ran on the handset: `main.rs` 864 lines, `arch/hsusb.rs` 843,
`arch/ramcons.rs` 209, `arch/pcomm.rs` 203, `arch/mm.rs` 217, `arch/trap.rs` 105. **The handset branch uses `cpu`,
`mm`, `trap`, `ramcons`, `pcomm` and `hsusb`** — `arch/gic`, `arch/serial`, `arch/timer` and all of `drivers/`
(`ccm`, `epdc`, `i2c`, `max77696`, `wdog`) are i.MX6/PW3 code that the `Startim1` path never enters. On the handset,
Phase 0 is now: `ramcons::init` → identity/memory/tags → `mm::self_test` → `trap::self_test` → `pcomm::ready` →
USB probe (three clock RPCs, then the first read of the block) → device-mode bring-up → poll loop that answers ep0
and pumps the console out of bulk IN → sentinel → `pcomm::reset`. It does not park in the dark any more, and every
stage names itself in the log before it runs, so a boot that dies mid-stage says which one.

### The handset crates — `crates/lucina-hsusb`, `crates/lucina-ramcons`

`crates/lucina-hsusb`: 12 files, 5,539 lines, **85 host tests passing** (`cargo test -p lucina-hsusb`, 2026-12-05).
Device mode for the ChipIdea/UsbDevCore block at `0xa0800000`: the bring-up in the order the vendor's own LK drives
it (`seq.rs`, one write at a time against `hsusb.c` line numbers), the ULPI viewport (`ulpi.rs`), the dTD/dQH
builder (`queue.rs`, `model.rs`), ep0 (`ep0.rs`), descriptors (`desc.rs`), the bulk pump (`bulk.rs`). It reached
stage S4 on silicon — enumeration plus a bulk-IN stream — see `docs/07-usb-bring-up.md`.

`crates/lucina-ramcons`: 1,070 lines, **30 host tests passing**. The session header, the append-only sink and
`clean_range`, the write-back rounding that was the S4 bug (see `docs/07-usb-bring-up.md` § *The defect*). Host-side
arithmetic for something only the handset can exercise is exactly why the rounding was moved into this crate.

### The boot-image tooling — `crates/lucina-bootimg` + `scripts/pack-startim1.sh`

This is the part that stands in for a bootloader config: 1,272 lines, 16 host tests, encoding Android boot-image
header v0 with page rounding and the partition-size ceiling. `scripts/pack-startim1.sh` builds the kernel, packs it
at page 2048 / `base 0x00200000` / kernel `0x00208000` / tags `0x00200100` / cmdline
`lucinaos.board=startim1 console=ttyMSM0`, takes its ceiling from the partition table rather than a hardcoded
number, and **tests its own gate**: 7,337,985 bytes of kernel must be refused, and the same kernel must pack when
uncapped. A packer that never refuses is not a gate.

The image RAM-booted on the handset on 2026-12-04 is 45,056 B (kernel 42,824 B, ramdisk 0),
`5600417f6225957b1914dc23c09c6da64e71e2698835264f9e411a4433f3f2d7` — that build is the one that could not boot (see
*The Phase 0 boot fault*); the hash is recorded because it identifies what LK accepted, not what ran. The image that
ran on 2026-12-05 is 71,680 B, `9d6b3eaa1100251c…` (full hash under *Where this stands*).

### Minimal Diana userspace — `userspace/crates/lucina-init`

7,725 lines, 113 host tests passing, with a `Board::Startim1` that is honest about being nothing yet: it is named
**only** from the kernel command line (no ATAG or compatible string could identify it), its hostname is
`lucinaos`, coldplug is off, and `startim1_children()` returns an **empty list**. That emptiness is the documented
statement that there is nothing to start: no driver for the large-block NAND (hardware BCH layout unknown), no
MIPI-DSI panel driver, no MSM v7 UART — so no shell, no getty, no rootfs. `setup()` reports the board as having no
LucinaOS rootfs.

It is **not in the handset image at all yet**: the packer deliberately emits `ramdisk 0 bytes`. The payload package
(kernel Image + initramfs) is Phase 1, and it has to fit in the same 7,340,032 bytes as everything else. A first
package of that shape exists on the host — `out/diana-startim1/lucina-diana.img`, 5,089,280 B, built 2026-12-05 from
the stock vendor kernel (3,535,780 B, the same size as `firmware/zImage`'s kernel field) and our own
1,549,569-byte initramfs — and as of 2026-12-05 18:18 **that file is what this handset boots into**, in both
`recovery` and `boot`, on the owner's instruction. It was booted from DRAM first (`fastboot boot`) and only then
written, and the write was confirmed by hashing the partitions on the device rather than by trusting `OKAY`:

```
$ ssh root@<rndis-ip>              # the handset's own address on the cable; no key press, no fastboot, no adb: it boots here by itself
Linux lucinaos 2.6.38.6+ #1 PREEMPT Sat Jun 8 14:57:28 CST 2013 armv7l GNU/Linux
uid=0(root) gid=0(root)
$ for p in 10 13; do dd if=/dev/mtdblock$p bs=1024 count=4970 | sha256sum; done
203e1ed74f03fc154b478196df655bf61c1966da334057d779cd80c335986d07   # boot
203e1ed74f03fc154b478196df655bf61c1966da334057d779cd80c335986d07   # recovery
```

`adb devices` is empty after the write, which is the observable difference between this and every previous day:
Android is no longer the default boot. What is still true from the paragraph above is the part about
`lucina-init` — the shell answering here comes from the BusyBox `/init` in that ramdisk plus the Rust binaries in
`/sbin`, not from the Diana userspace crate, and there is still no NAND, panel or MSM UART driver in the kernel
port. `docs/02-boot-chain.md` and § *Why not just flash `recovery`?* below are the reasoning that preceded this,
and it is kept because it still constrains what may be written next.

## The Phase 0 boot fault (found 2026-12-04)

`kernel/armv7/src/arch/boot.S` derived the DRAM base by masking the load address with `0xF8000000` — round
down to 128 MiB, the Linux `PHYS_OFFSET` assumption that holds for the boards this port was written against.
The StarTim loads at `0x00208000`, so the mask yields **0**, and that one register breaks three things at once:

| Effect | Where |
|---|---|
| Relocation destination `0x00008000`, **below the first byte of RAM** (`/proc/iomem`: System RAM `00200000-0a6fffff`); `cmp r4, r6` takes the copy path rather than `boot_hang` | `add r6, r5, #TEXT_OFFSET` |
| PA/VA delta wrong by `0x00200000`, and the boot table maps DRAM from physical 0 — the first VA section *and* the first PA section both come from `r5 >> 20` | `sub r9, r5, r7`, `map_sections` |
| `kernel_main(dtb, dram = 0, load)` → `early_board(midr, 0)` returns `None`, the branch is skipped and Phase 0 falls through to the **i.MX6** path (UART, CCM, PL310, GIC, GPT, WDOG) on Qualcomm silicon | `mov r1, r5`, `main.rs` |

The fix rounds to a 1 MiB section (`DRAM_MASK = 0xFFF00000`): `0x00208000 → 0x00200000`, unchanged for the other
boards (`0x10010000 → 0x10000000`, `0x80008000 → 0x80000000`). Each is loaded within 1 MiB above the first byte of
its RAM, which is what makes the rounding the base and not a guess at it.

Two details that are easy to get wrong:

* Compute the base **before** the `reloc` label. The overlapping-copy path lands the image at `DRAM + 32 MiB` and
  re-enters at `reloc`, so deriving the base again inside the loop takes the scratch address for the base.
* `r1` as handed over by LK is the **machine type (3351)**, not a DRAM base, and it is scratch from the copy loop
  onward. Board selection uses MIDR + DRAM base instead — part `0x0c05` is the Cortex-A5 (the device reports
  `CPU id 410fc051`), which neither of the two Cortex-A9 boards has.

## Console: the preserved RAM console

This is the cheapest real signal and needs no UART, no framebuffer and no root. The vendor kernel keeps a
**reboot-persistent** RAM console whose read-back node is world-readable:

* `dmesg`: `ram_console: got buffer at a700000, size 40000` and `ram_console: found existing buffer, size 41390,
  start 41390` — "found existing" is the proof the region survives a warm reboot;
* `/proc/iomem`: `0a700000-0a73ffff : ram_console` (reserved, just above System RAM);
* `/proc/last_kmsg` is `-r--r--r-- root root 41390` and reads as uid `2000`.

The old-path reader needs **no header**. `ram_console_read_old` (`Image.raw` file offset `0x388294`) returns EOF
once `*ppos >= [rc+12]`, clamps `count` to `[rc+12] - off`, and `copy_to_user`s from `[rc+8] + off`; `rc` is
`ram_console_buffer` (`0xc08f14f8`, `.bss`) holding the buffer VA at +8 and the byte length at +12. There is no
magic word to satisfy, so plain NUL-terminated ASCII at the start of physical `0x0a700000` is the channel.

It is reachable from the port with no new mapping work: `LINEAR_MIB = 512` / `LINEAR_SIZE = 512 << 20` covers
`dram .. dram + 512 MiB`, so `mm::phys_to_virt(0x0a700000)` is valid once the base is fixed. Do not reject the
address for sitting just outside the reported `ATAG_MEM` bank.

The test, which writes nothing:

1. `bash scripts/pack-startim1.sh`
2. Phase 0 logs to physical `0x0a700000`, then asks the modem for a warm reset
3. `adb reboot bootloader` → `fastboot boot out/startim1/lucina-startim1.img` → expect `Booting OKAY`
4. let it boot back into Android, `adb wait-for-device`
5. `adb shell cat /proc/last_kmsg` — our lines present means Phase 0 **executed**; absent while the buffer is
   otherwise valid means it did not reach them. Android reuses the region for its own log after copying the old
   content out, so read the head of the file, not the tail.

**Run 2026-12-05, and it passed.** `last_kmsg-ram-usb21.txt` is 65 lines, 5,389 B, and every one of them is ours —
`LUCINA-STARTIM1-PHASE0-BEGIN` at the top, `LUCINA-STARTIM1-PHASE0-RESET requested cmd 3 reason 0x00000000
(normal)` at the bottom, no vendor Android text mixed in. So "plain text works" is settled rather than assumed: no
magic word, no header, and the vendor reader stops at our terminator. Step 4 no longer needs a hand on the handset,
because the run resets itself; and the log is no longer only a post-mortem — the same boot's bytes came off bulk IN
while the kernel was running (`docs/07-usb-bring-up.md`).

The remaining caveat that this does *not* settle: a power cycle loses the window, so "dark phone, empty
`last_kmsg`" still has two readings. Only the warm path is proven to preserve it.

## Hardware work still to do (in order)

1. ~~**Build the RAM-console log writer**~~ — **done, and it has been observed on the handset twice over two
   transports** (RAM console read back from `last_kmsg`, and the same boot streamed live over USB bulk:
   `docs/07-usb-bring-up.md`). The fallbacks it was meant to make unnecessary — notification LED
   (`led-gpio-pdm` at `a9d00040-a9d00047`), MSM watchdog as a timing signal — stay unused. `CONFIG_WATCHDOG` is not
   set in the vendor kernel, so a WDT base would still have to come from `Image.raw`, never from another Qualcomm
   generation.
2. **`msm_nand`** (page 2048 / OOB 64 / hardware BCH) to read/write the 10 readable partitions; this is also
   the remaining way to reach the 8 unreadable ones if the apps NAND controller is the same.
3. **ICU** (MSM interrupt controller, not a GIC) and the MSM timer, then `msm_serial` at `0xa9a00000`.
4. `msm_sdcc` (SD card) — still to do. **`msm_hsusb` device mode is at S4**: enumeration plus a bulk-IN console
   stream on real silicon (`docs/07-usb-bring-up.md`), so the debugging transport a headless bring-up needed exists.
   What is not done on that path: an ACM/CDC composition, the interrupt endpoint, and any host-facing write that
   could move a partition — which is where the flashing rules in `AGENTS.md` begin to bite.
5. Panel, then `lucina-init` as PID 1. The driver registered on this device is `mipi_hx8357`
   (`mipi_hx8357_lcd_init lcd_id_value=1`, `_probe`, `_on`/`_off`, "Changing to DSI Single Mode Configuration",
   `fb_num 3. type: 8`); the string `mipi_dsi_panel_power ili9487 reset` is that helper's log text, not a second
   panel. `mipi_dsi` is at `0xa1100000`, `mdp` at `0xaa200000`. The 2,490,368-byte allocation at physical
   `0x00cc8000` and `FrameBuffer[0] 320x480 size=921600` are **vendor-kernel** allocations, not an established LK
   splash address — a Phase-0 framebuffer write cannot simply reuse them.

Reference material: the vendor kernel is `firmware/Image.raw` (base `0xC0008000`) with the full symbol table in
`kernel/kallsyms.txt`; every driver's register writes and probe order can be read from it (`docs/06-drivers.md`).

## Why not just flash `recovery`?

`recovery` is the only partition this project may write *on its own initiative*, and only with the owner's
go-ahead. Its stock image is dumped and double-verified (`firmware/recovery.bin`, `55050662…5681`, matching an
independent second copy — see `docs/04-dump.md`), and `mtd13` is `0x700000` = 7,340,032 B, exactly the dumped
size, so the write is reversible. `boot` is not a normal candidate either, and was written once, on 2026-12-05,
because the owner asked for that exact write in the conversation and the stock image was hashed first
(`dumps-sd/startim-dump/boot.bin`, `55c0245942abccef…`, 5,505,024 B) so it could be put back. `system`, `EFS2`,
`MIBIB`, `AMSS`, `APPSBL`, `OEMSBL*`, `QCSBL`, `SIM_SECURE` are never candidates at all — and six of them have no
usable backup in the dump set, their files being zero bytes — and the recovery's own OTA signature check cannot be
defeated with the AOSP public test key (`docs/03-root-diary.md`).

Three gates stood in front of it. Two have closed, and the one that closed is the interesting one:

1. ~~No Phase 0 execution has ever been observed~~ — observed 2026-12-05, over two transports
   (*Where this stands*, `docs/07-usb-bring-up.md`). What it bought is not a Phase-0 write: the bare-metal kernel
   still has no NAND driver, no rootfs and no shell, so putting *it* in `recovery` would buy a bootable dead end.
   What went into the flash is the Diana package — stock vendor kernel, our initramfs — which does have a shell.
2. ~~Whether LK signature-checks the boot and recovery images is unknown~~ — **answered by the write itself**:
   an unsigned `bootimg` header-version-0 image now boots from `boot` and from `recovery` with nothing pressed and
   nothing verified, so this LK does not enforce a signature on either partition. That was the kill gate for this
   port, and it did not fire. Settling it from `APPSBL` bytes is still open, and still unnecessary.
3. An ECC-corrected writer (page 2048, OOB 64, hardware BCH, ping-pong dual controller at `0xa0a00000`) exists in
   no crate yet. Unchanged: `fastboot`'s own writer does the ECC, which is why the partition is hashed back out of
   `mtdblock` afterwards rather than assumed from `OKAY`. A raw `mtdblock` write from our side would still not
   survive the layout.

The RAM path — `fastboot boot`, which this LK answers and which writes nothing — is what made step 1 and the image
choice safe to settle first, and it stays the default way to test a kernel change. `fastboot getvar` is never
issued against this handset (it resets the USB stack and can brick it); the boot loader is confirmed by
`18d1:d00d` on the bus.

## Known blockers from the LK side

`fastboot boot firmware/boot.bin` (the stock 5.5 MB image) is refused with `incomplete bootimage`, while a
71,680-byte LucinaOS image is accepted and boots from RAM (`Sending 'boot.img' (70 KB) OKAY [0.019s]` /
`Booting OKAY [0.004s]`, 2026-12-05). If a bigger LucinaOS image is needed (kernel + initramfs), the LK's size
accounting must be understood first — see `docs/02-boot-chain.md`.
