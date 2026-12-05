# 07 — USB device mode: the console off the wire (2026-12-05)

Field results for the staged device-mode bring-up (`S0`–`S4`), from the handset, in the order the commands print
them. Every quoted line is copied out of a file; the files and their SHA-256 prefixes are in *Evidence* below.

**Nothing was written to NAND in any run described here.** `recovery` (7,340,032 B) is the only partition this
project may ever write, it has not been written, and it stays as dumped (`docs/04-dump.md`). `boot`, `system`,
`EFS2`, `MIBIB`, `AMSS`, `APPSBL`, `OEMSBL*`, `QCSBL`, `SIM_SECURE` have never been touched. **`fastboot getvar` is
never issued at this handset** — it resets the USB stack and can brick the phone; boot-loader state is read from the
bus (`lsusb`) instead (`docs/02-boot-chain.md`).

## The loop: this LK runs a boot image out of DRAM

`fastboot boot <bootimg>` is supported and it is the whole reason a Phase-0 cycle is cheap (`ram-cycle-usb20.log`):

```
  Sending 'boot.img' (70 KB)                         OKAY [  0.019s]
  Booting                                            OKAY [  0.004s]
  Finished. Total time: 0.023s
```

The image is handed over the cable and executes from `0x00208000`. So:

* **no NAND write, and no partition selection.** Android is not needed to choose anything — it appears once per
  cycle and only as the *reader* of the log, because our console lives in the DRAM the vendor kernel exposes as
  `/proc/last_kmsg`. A bad experiment now costs a reboot, not a re-flash.
* one cycle, first script line to the bulk stream on disk: **68 s, 68 s, 69 s** (`ram-cycle-usb19/20/21.log`
  timestamps, 17:33:58→17:35:06, 17:41:53→17:43:01, 17:44:33→17:45:42).
* the run ends by itself. The last line of each boot's log is
  `LUCINA-STARTIM1-PHASE0-RESET requested cmd 3 reason 0x00000000 (normal)` — a `PCOM_RESET_CHIP` RPC to the modem
  (`docs/02-boot-chain.md`) — Android came back up on its own, and the log read back afterwards. **Holding Power is
  no longer part of the loop**; that is a cold PMIC shutdown, it browns DRAM out, and it makes "the image never ran"
  and "the log was lost at reset" look identical.

Encoded as `scripts/startim1-ram-cycle.sh <img> [out.txt]` (not committed here; in the port worktree).

## The stages, and the line that says each one

From `evidence/startim1-usb/last_kmsg-ram-usb21.txt`, line numbers are that file's.

| Stage | On silicon | The line that says it |
|---|---|---|
| S0 map + read | done | 15: `usbmem carvecache w 5a5a1234 r 5a5a1234 ok` — the device section really is non-cacheable, so a store there is on the bus. 22: `usbcap id 0042fa05 hwgeneral 000005c2 hwdevice 00000021 caplen 40 hcparams 00010011 dciversion 0001` |
| S1 PHY | done | 21: `usbphy 31 4a->4a 32 30->30 36 02->02` — three ULPI registers read back through the viewport, so the transceiver is clocked and answering |
| S2 attach | done | 28: `usbpoll sts 00000044 reset true suspend false setup false speed High`; 29: `portsc 88000a05`. **High speed** = 480 Mbit on the block at `0xa0800000` |
| S3 ep0 | done | 33–56: `usbsetup GET_DESCRIPTOR … len 64/18/9/32/255`, 41: `usbsetup SET_ADDRESS …`, then `SET_CONFIGURATION`; 63: `usb end phase Configured online true …` |
| S4 bulk log | done | 24: `usbeps bulk in 1/512 out 1/512 config 32 endpoints 2`; 63: `… sent 5067`; and on the host, the same boot read back **5,083 bytes** off bulk IN (`last_kmsg-ram-usb21-bulk.txt`) |

Q-SPEED closes here and it closes on our own registers: the connector reaches the high-speed block at
`0xa0800000`, because the port that our code drove reports **High speed** and the host then configured it. (Q-DESC —
whether the vendor's LK had driven this same controller at 480 Mbit — is recorded as answered in the internal notes
from a `/sys/bus/usb/devices/1-11` read of `speed=480` for `283b:2053`; **that output is not in this repo's evidence
set**, so treat it as reported rather than as published here.)

## What the handset looks like on the cable

`283b:7627`, High speed, `Phase::Configured`, one vendor-specific (class `0xff`) interface with a bulk pair of 512.
That PID is the number this port chose — the vendor's on this handset are `283b:2050`, `2051` and `2053`
(`docs/01-device.md`) — so seeing it on the bus is itself the answer to "is that our kernel". The host-side
attestation is indirect but hard to fake: `scripts/startim1-usb-log.py` only writes a file after
`usb.core.find(idVendor=0x283b, idProduct=0x7627)` returns a device, it takes the bulk IN address from the
*descriptor the device served*, and the bytes it wrote are an exact prefix of that boot's log (next section).

Because the interface is class `0xff`, Linux binds no driver to it and the script claims it directly.

## The defect: 87% of the first stream was NUL

The first bulk stream (`last_kmsg-ram-usb19-bulk.txt`, `8673e84b4eb4230a…`) arrived as 5,035 bytes of which
**4,399 were NUL — 87%** — while the *same* boot's `last_kmsg` was complete and correct. The giveaway is at the
front: `cmp` against the log diverges at **byte 21**, and the first 20 bytes are `LUCINA-STARTIM1-PHAS` (counted off
the file). 20 is `32 − 12`: one Cortex-A5 cache line (`arch/ramcons.rs`, `LINE = 32`) minus the 12-byte session
header (`lucina-ramcons::HEADER = 12`, in a `STARTIM1_CAP = 256 KiB` window). Exactly one line was cleaned on
purpose, and everything else the DMA found was whatever DRAM already held. **That is not a USB bug. It is a
write-back bug with a USB-shaped symptom.**

`kernel/armv7/src/arch/ramcons.rs` (pre-fix) ended its range like this:

```rust
let end = base + (to.div_ceil(LINE)).min(lucina_ramcons::STARTIM1_CAP);
```

`to.div_ceil(LINE)` is a **line count**; `end` is a **byte offset**. Worked out against the log's real cursors:

| call | `from..to` | `start` | `end` | lines cleaned |
|---|---|---|---|---|
| `init()`'s clear | `0..262144` | 0 | 8192 | 256 — the first 8 KiB of **zeros**, which is what the DMA then read |
| the first append (`begin`, 28 chars + `\n`) | `12..41` | 0 | 2 | **1** — window bytes `0..32`, i.e. the header plus exactly 20 text bytes |
| any later append | `41..86` | 32 | 3 | 0 — `start > end`, the loop never runs |

So: one line of text ever got cleaned on purpose, the rest stayed in L1, and the DMA — which reads DRAM and nothing
else — streamed zeros over the gap. The measured shape of the stream agrees with cache lines rather than with
packets: **636 text bytes in 18 fragments** (20, 64, 6, 96, 32, 38, 64, …), 11 of them exact multiples of 32. A
framing, CRC or scheduling fault would not produce that; a dirty cache does. `last_kmsg` looked complete because the
whole log is 5,389 bytes (`stat -c %s` on `last_kmsg-ram-usb19.txt`, 65 lines) and `finish()` ends with a whole-window
`flush(0, CAP)`, which pre-fix cleaned the first 8,192 offsets of the window — the same broken arithmetic, this time
accidentally large enough to cover the log. That is the trap in a post-mortem channel: it can read correctly while the
live path is broken.

The bug is **not** in USB, not in the cache hardware, not in the PL310 question (there is no outer cache in this
port's map, and nothing here depends on one), and not in the dTD page pointers. It is one `div_ceil` whose result was
used in the wrong unit.

The rounding now lives in `lucina-ramcons::clean_range(from, to, line, cap) -> (start, end)`, in the crate rather
than in the assembly-adjacent arch module, because that is where it can be tested on a host:

* `a_write_back_covers_every_line_the_range_touches` pins the offsets — `clean_range(12, 41, 32, ·) == (0, 64)` and
  not `(0, 2)`;
* `the_flush_ranges_of_a_log_cover_the_whole_log` asserts the property the driver actually needs: for every append,
  the cleaned range *contains* the appended range.

Measured on the host 2026-12-05: `cargo test -p lucina-ramcons` **30 passed**, `cargo test -p lucina-hsusb`
**85 passed**, 0 failed.

After the fix, two consecutive boots streamed the console byte-exact:

| run | host bytes | NULs | kernel `sent` | identical prefix of that boot's log |
|---|---|---|---|---|
| usb20 | 5,035 | 0 | 5035 | yes (`cmp`, first 5,035 bytes) |
| usb21 | 5,083 | 0 | 5067 | yes (`cmp`, first 5,083 bytes) |

Each bulk file equals the first *n* bytes of the same boot's `/proc/last_kmsg` with the `\r` that `adb shell cat`
inserts stripped (`5,389` → `5,324` bytes). usb20's kernel counter and the host agree exactly (`sent 5035`, 5,035
read). usb21's does not: `sent 5067` against 5,083 bytes on the host. **Why is unresolved and not smoothed over
here** — the `sent` value is printed on line 63, one line after the last the reader caught (`usblive 600/600`, line
62), so the counter and the stream are not snapshots of the same instant, but that ordering does not account for 16
bytes by itself. Both runs carry zero NULs, which is the claim the fix rests on; the counter equality is usb20's.

The publishable lesson, since it is the part that generalises: a write-back cache makes a *count* and a *range*
look interchangeable right up to the point where a DMA engine votes. The three suspects in this failure — the USB
controller, the cache hardware, the dTD page pointers — were all innocent, and all three were investigate-able at
length. The 20-byte fragment decided the question in one measurement.

## Host tooling (port worktree, not committed here)

* `scripts/startim1-ram-cycle.sh <img> [out.txt]` — one RAM-boot cycle: get to the boot loader, start the reader,
  `fastboot boot`, wait for Android, `cat /proc/last_kmsg`. No `getvar`, no writes, and it prints the image's
  SHA-256 prefix and size so a run can be tied to a build.
* `scripts/startim1-usb-log.py --out F --wait 150 --seconds 90` — the live reader: find `283b:7627`, take the
  configuration (and issue `set_configuration` if the host skipped it), read bulk IN in 16 KiB chunks —
  `MAX_USBFS_BULK_SIZE`, the same chunk the kernel arms in one descriptor, so a URB ends where a chunk ends.
  pyusb 1.3.1 gotchas it now encodes: the timeout exception is `usb.core.USBTimeoutError` (there is no
  `USBErrorTimeout`), there is no `Device.close` (use `usb.util.dispose_resources`), and
  `usb.util.endpoint_address` **masks the direction bit off**, so `dev.read` must be handed `bEndpointAddress`
  itself. The reader left a `.meta` traceback beside each bulk file (`install/last_kmsg-ram-usb{19,20}-bulk.txt.meta`
  are identical, `f517a7645a877eb1…` 1,996 B; `-usb21` is `afba7c9f47103946…` 385 B — not in the *Evidence* table,
  they are in the worktree). All three die on the *cleanup* path, at `dev.close()` (`line 142` for usb19/20,
  `line 159` for usb21 — different script revisions), which is what the `Device.close` note above is there to fix.
  The reads had already returned and the files were already closed for writing, so the byte counts stand; the
  crash is why the reader looks like it failed on a run whose stream is fine.

## Evidence

Kept with the internal worktree under `evidence/startim1-usb/`; not committed here — this repo carries no
`evidence/` tree, and handset/vendor captures stay out of it. The prefixes below let anyone holding that worktree
check every quote on this page. All ten were re-checked 2026-12-05 with `sha256sum`, and the byte counts and NUL
counts with `stat` and `tr -dc '\000' | wc -c`:

| file | bytes | sha256 |
|---|---|---|
| `last_kmsg-ram-usb19.txt` | 5,389 | `685174f1c66fbe71…` |
| `last_kmsg-ram-usb19-bulk.txt` | 5,035 | `8673e84b4eb4230a…` — the defect: 4,399 NULs |
| `last_kmsg-ram-usb20.txt` | 5,389 | `c8fb5a4d97e43be1…` |
| `last_kmsg-ram-usb20-bulk.txt` | 5,035 | `2e1cf3de9e61c5d2…` — 0 NULs |
| `last_kmsg-ram-usb21.txt` | 5,389 | `bcfe2366078496fa…` |
| `last_kmsg-ram-usb21-bulk.txt` | 5,083 | `ae42a81adb69f2d8…` — 0 NULs |
| `ram-cycle-usb19.log` | 8,075 | `7c33b5a295c57ba6…` |
| `ram-cycle-usb20.log` | 8,123 | `bd38c0ed6c30aa12…` |
| `ram-cycle-usb21.log` | 6,152 | `0937af9df1b7801b…` |
| `vendor-reg-window-2026-12-05.txt` | 3,840 | `5fa47d492dcafa96…` |

**The images that were booted.** Every run prints the image and its digest on its first line, so the three runs are
three different builds:

```
17:33:58 ram-cycle: image out/startim1/lucina-startim1.img (71680 bytes) sha256 bcbe7e65948f981c   # usb19
17:41:53 ram-cycle: image out/startim1/lucina-startim1.img (71680 bytes) sha256 9d6b3eaa1100251c   # usb20
17:44:33 ram-cycle: image out/startim1/lucina-startim1.img (71680 bytes) sha256 9d6b3eaa1100251c   # usb21
```

So usb20 and usb21 — the two clean streams — ran the *same* image, `9d6b3eaa1100251c…`, 71,680 B. The full digest of
that build was taken with `sha256sum` on 2026-12-05 while it was still at that path
(`9d6b3eaa1100251cd7be3db0662668ae4b18b4fd82e6e23178628e79ca093026`); the worktree has since rebuilt the path to
`a4165d1c071f917c60eb8d3b82341829864113e59649854101b56cb8d7c94799`, still 71,680 B, whose header reads back as
`header_version 0`, `page_size 2048`, kernel 67,768 B `@ file 0x800, load 0x00208000`, ramdisk 0 B,
`tags_addr 0x00200100`, board `"startim1"`. **Nothing has been booted from that newer file on the handset**, so it is
not evidence for anything on this page. usb19's `bcbe7e65948f981c` is quoted from its log line only; that file is
gone and the digest was never re-verified.

## Still unresolved — published as unresolved

1. **`USBMODE` (`base+0x1a8`) reads a value this port does not write.** The register-window dump has
   `1a8 0x00000012` — device mode in the low two bits, plus the `0x10` bit, whose name and meaning no source read in
   this project settles (the internal notes call the nibble `ENDI`) — while `crates/lucina-hsusb/src/seq.rs` writes
   `USBMODE_DEVICE = 0x02` (verbatim from `hsusb.c:666`, and asserted as `0x0000_0002` in that file's own sequence
   test). *What each statement rests on:* row `1a8` of `vendor-reg-window-2026-12-05.txt` (`5fa47d492dcafa96…`) for
   the `0x12`; the source plus the log's `usbboot 11/14 …` line, which shows that step ran, for the `0x02`. **Two
   further things are unverified about the `0x12`: how that dump was captured is not written down in the evidence
   set, and the internal notes attribute the value to the *vendor system* rather than to the boot loader.** So the
   discrepancy is published as open, not as a vendor requirement this port is missing. Enumeration and bulk IN worked
   with `0x02` in both good runs, which is an observation and not a resolution.
2. **`USBCMD` bit 19 (`0x00080000`).** Q-UNNAMED from the analysis phase is still unnamed: all three of the LK's
   `USBCMD` writes set it and no source read in this project names it. This port copies it verbatim
   (`cmd 00080001` on line 27 of each log, `USB_USBCMD = 0x0140`), and the same offset in the register-window dump
   reads `0x00000001` — bit 19 gone. So the two measurements disagree about a bit nobody can name. Kept because
   dropping it is the risky direction, not because its function is known.
3. **Which configuration this device serves.** One boot logs both lengths: line 23
   `usbid 283b:7627 descs 7 bytes config 18 endpoints 0` and line 24
   `usbeps bulk in 1/512 out 1/512 config 32 endpoints 2`. The host asked for 32 (line 53:
   `usbsetup GET_DESCRIPTOR type 80 req 06 value 0200 index 0000 len 32`) and then configured the device, so the
   cable saw the second number; the first is what our own survey of the descriptor block printed, 18 bytes and zero
   endpoints. Reading of `lsusb` output on the host is cited in the internal notes but **the literal `lsusb` dump is
   not in the evidence set**, so it is not claimed here — the setup requests logged by the device are the host-side
   evidence this repo has.
4. **Endpoint 2 exists in hardware.** `ENDPTCTRL(2) = 0x008C0000` at `+0x1c8` of the same dump, i.e. the interrupt
   endpoint the next stages (S5/S6) would want is there. `ENDPTCTRL`'s stride on this generation is still
   unconfirmed (the LK header says `0x1c0 + 4n`; a device-side sweep read `+0x200…+0x238` as fifteen identical
   `0x001f001f` words), and nothing in this section depends on which is right.

## What is *not* claimed by this page

* **Not the SSH shell, and not Diana.** Everything measured here is the **bare-metal Phase-0 kernel**: it boots from
  RAM, enumerates as `283b:7627`, and streams its console over bulk IN. The image that provides a shell —
  `out/diana-startim1/lucina-diana.img`, 5,089,280 B, stock vendor kernel plus our initramfs — is a different
  artifact, and it reaches root over RNDIS through the *vendor* kernel's USB stack, not through `crates/lucina-hsusb`.
  That result and the flash it preceded are recorded in `docs/05-lucinaos.md`, not here.
* **No bulk-IN byte from a flashed image.** The two good streams (usb20, usb21) came out of `fastboot boot`, which
  writes nothing; the NAND write that happened later on 2026-12-05 involved no USB code of this port at all.
* S5/S6 (a usable ACM/CDC composition, interrupt endpoints, an actual flashing or shell transport) are not started.
  Phase 0 still has no NAND driver, no panel driver and no MSM UART (`docs/05-lucinaos.md`).
