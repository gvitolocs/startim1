# 05 — LucinaOS on the StarTim 1

## Where this stands

LucinaOS's ARMv7 Phase 0 kernel boots on the handset through LK `fastboot boot` (RAM only, nothing written).
It proves the ATAG handoff, the short-descriptor MMU and the vector table on real hardware. It has **no console
yet**, so Phase 0 parks with IRQs masked and the phone stays dark; hold Power to come back.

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

## Hardware work still to do (in order)

1. **A console.** Phase 0 has none: `CONFIG_MSM_DEBUG_UART_NONE=y`, no UART pads, `ttyMSM0` is behind the USB
   connector. Practical options: (a) write a framebuffer the bootloader already initialised (LK draws a splash;
   the panel is HX8357 over MIPI-DSI, `msm_fb` 320x480), (b) the red notification LED, (c) arm the MSM watchdog
   to reset after N seconds so the phone returns by itself and the timing itself is the signal.
2. **`msm_nand`** (page 2048 / OOB 64 / hardware BCH) to read/write the 10 readable partitions; this is also
   the remaining way to reach the 8 unreadable ones if the apps NAND controller is the same.
3. **ICU** (MSM interrupt controller, not a GIC) and the MSM timer, then `msm_serial` at `0xa9a00000`.
4. `msm_sdcc` (SD card), `msm_hsusb` (USB) — the two practical transport paths for a headless bring-up.
5. Panel (HX8357 DSI), then `lucina-init` as PID 1.

Reference material: the vendor kernel is `firmware/Image.raw` (base `0xC0008000`) with the full symbol table in
`kernel/kallsyms.txt`; every driver's register writes and probe order can be read from it (`docs/06-drivers.md`).

## Why not just flash `recovery`?

`recovery` is the only partition this project may write, and only with the owner's explicit go-ahead. Its stock
image is dumped (`firmware/recovery.bin`), so the write is reversible — but `fastboot flash recovery` has not
been done and is not done automatically. The RAM path above gives the same test without any write.

## Known blockers from the LK side

`fastboot boot firmware/boot.bin` (the stock 5.5 MB image) is refused with `incomplete bootimage`, while the
43 KB LucinaOS image is accepted. If a bigger LucinaOS image is needed (kernel + initramfs), the LK's size
accounting must be understood first — see `docs/02-boot-chain.md`.
