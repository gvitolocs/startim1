# 05 — LucinaOS on the StarTim 1

## Where this stands

**Phase 0 has never been confirmed to execute on the handset.** The only observation is LK answering
`Booting OKAY` to `fastboot boot`, which proves LK accepted the image and jumped to it — not that one
instruction of our kernel ran. Phase 0 has no console, so there was nothing to observe either way.

As of 2026-12-04 the reason is known: the ARMv7 relocation code derived the DRAM base in a way that is false on
this handset, so the committed image could not have booted (see *The Phase 0 boot fault*). The ATAG handoff, the
short-descriptor MMU and the vector table are **established in QEMU and on paper, not on this device**.
`scripts/lucina-startim1.img` is committed as the pre-fix image and is known not to boot here.

The Rust port lives in the LucinaOS repo (`kernel/armv7`, `crates/lucina-atag`, `crates/lucina-mtd`,
`crates/lucina-bootimg`, `scripts/pack-startim1.sh`), worktree `startim1-port`.

## Boot image

* Android boot image, header v0, **page 2048**, `base 0x00200000`.
* kernel `0x00208000`, tags `0x00200100`, ramdisk `0x04000000`, cmdline `lucinaos.board=startim1 console=ttyMSM0`.
* Size gate: the produced image must fit `recovery` (7,340,032 B); Phase 0 is ~43 KB.
* `scripts/pack-startim1.sh` builds `out/startim1/lucina-startim1.img` (a copy is committed as
  `scripts/lucina-startim1.img`).

```
adb reboot bootloader          # LK fastboot, 18d1:d00d
fastboot boot scripts/lucina-startim1.img   # -> "Booting OKAY"
# phone now runs Phase 0, dark; hold Power ~10 s to return
```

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

The test, which writes nothing — needs a person at the handset for step 4:

1. `bash scripts/pack-startim1.sh`
2. Phase 0 logs to physical `0x0a700000`, then parks
3. `adb reboot bootloader` → `fastboot boot out/startim1/lucina-startim1.img` → expect `Booting OKAY`
4. hold Power ~10 s, let it boot back into Android, `adb wait-for-device`
5. `adb shell cat /proc/last_kmsg` — our lines present means Phase 0 **executed**; absent while the buffer is
   otherwise valid means it did not reach them. Android reuses the region for its own log after copying the old
   content out, so read the head of the file, not the tail.

A dark phone with a clean `last_kmsg` is a result, not an inconclusive run. Treat "plain text works" as the
hypothesis this test settles — the length the probe derives comes from `platform_data`, and that path is not
fully read yet.

## Hardware work still to do (in order)

1. **Build the RAM-console log writer** (above) before anything else: it turns every later step into an
   observable one. Fallbacks, in order of cost: the notification LED (`led-gpio-pdm` at `a9d00040-a9d00047`),
   then the MSM watchdog as a pure timing signal. `CONFIG_WATCHDOG` is not set in the vendor kernel, so the WDT
   base must come from `Image.raw` — never from another Qualcomm generation.
2. **`msm_nand`** (page 2048 / OOB 64 / hardware BCH) to read/write the 10 readable partitions; this is also
   the remaining way to reach the 8 unreadable ones if the apps NAND controller is the same.
3. **ICU** (MSM interrupt controller, not a GIC) and the MSM timer, then `msm_serial` at `0xa9a00000`.
4. `msm_sdcc` (SD card), `msm_hsusb` (USB) — the two practical transport paths for a headless bring-up.
5. Panel, then `lucina-init` as PID 1. The driver registered on this device is `mipi_hx8357`
   (`mipi_hx8357_lcd_init lcd_id_value=1`, `_probe`, `_on`/`_off`, "Changing to DSI Single Mode Configuration",
   `fb_num 3. type: 8`); the string `mipi_dsi_panel_power ili9487 reset` is that helper's log text, not a second
   panel. `mipi_dsi` is at `0xa1100000`, `mdp` at `0xaa200000`. The 2,490,368-byte allocation at physical
   `0x00cc8000` and `FrameBuffer[0] 320x480 size=921600` are **vendor-kernel** allocations, not an established LK
   splash address — a Phase-0 framebuffer write cannot simply reuse them.

Reference material: the vendor kernel is `firmware/Image.raw` (base `0xC0008000`) with the full symbol table in
`kernel/kallsyms.txt`; every driver's register writes and probe order can be read from it (`docs/06-drivers.md`).

## Why not just flash `recovery`?

`recovery` is the only partition this project may write, and only with the owner's go-ahead. Its stock image is
dumped and double-verified (`firmware/recovery.bin`, `55050662…5681`, matching an independent second copy —
see `docs/04-dump.md`), and `mtd13` is `0x700000` = 7,340,032 B, exactly the dumped size, so the write is
reversible. `fastboot flash recovery` has **not** been done and is not done automatically.

Three gates still stand in front of it:

1. No Phase 0 execution has ever been observed (above), so there is nothing tested to write.
2. Whether LK signature-checks the recovery image is **unknown**, because settling it needs `APPSBL`, which reads
   zero bytes from Linux. `docs/02-boot-chain.md` treats an LK signature check as a kill gate for this port.
3. An ECC-corrected writer (page 2048, OOB 64, hardware BCH, ping-pong dual controller at `0xa0a00000`) exists in
   no crate yet; a raw `mtdblock` write would not survive the ECC layout.

The RAM path gives the same test without any write, and remains the only route in use.

## Known blockers from the LK side

`fastboot boot firmware/boot.bin` (the stock 5.5 MB image) is refused with `incomplete bootimage`, while the
43 KB LucinaOS image is accepted. If a bigger LucinaOS image is needed (kernel + initramfs), the LK's size
accounting must be understood first — see `docs/02-boot-chain.md`.
