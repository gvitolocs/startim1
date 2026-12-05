# 06 — Vendor kernel and drivers

## The image

`firmware/Image.raw` is the decompressed vendor kernel: 7,844,076 bytes, raw ARM (`vmlinux` body), load address
**0xC0008000**. It was recovered from `boot.bin` (kernel field) → `zImage` → gzip payload at offset `0x3f3e`.

Mapping: `file_offset = address - 0xC0008000`. Example: `sys_setresuid` = `0xc00b4258` → offset `0xac258`.

`kernel/kallsyms.txt` is the full symbol table captured from `/proc/kallsyms` (47,877 lines) — addresses are
stable (no KASLR on 2.6.38).

## Quick recipes

Disassemble a function:
```
arm-none-eabi-objdump -D -b binary -m arm --adjust-vma=0xc0008000 \
  --start-address=0xc0XXXXXX --stop-address=0xc0XXXXXX firmware/Image.raw
```

Load in Ghidra: import `Image.raw` as **Raw Binary**, language **ARM:LE:32:v7**, base `0xc0008000`, then apply
the kallsyms list (script in `scripts/ghidra-kallsyms.py`) to name functions. Ghidra 12 + REA is installed on
`nezopt` (`~/tools`, env `~/tools/rea-ghidra.env`); full auto-analysis of 7.8 MB is slow but workable.

Find a symbol: `grep " msm_nand" kernel/kallsyms.txt`.

## Symbols worth knowing

| symbol | address | why |
|---|---|---|
| `modprobe_path` | `0xc0745ca4` | the root write target (see `docs/03-root-diary.md`) |
| `sys_setresuid` | `0xc00b4258` | used to verify the Image↔kallsyms mapping |
| `init_cred` | `0xc07463d0` | data; useful for other creds-based tricks |
| `msm_serial` (ttyMSM0) | `0xa9a00000` (iomem) | console candidate |
| `msm_nand_phys` | `0xa0a00000` (iomem) | NAND controller |
| `msm_sdcc.1/.2` | `0xa0400000` / `0xa0500000` | SD card controllers |
| `msm_hsusb` | `0xa0800000` | USB device controller — driven from **our own** Phase-0 kernel since 2026-12-05; register-by-register results and what is still unknown are in `docs/07-usb-bring-up.md`, not here |
| `mipi_dsi` | `0xa1100000` | panel |

`msm_hsusb` is the one block on that list this port has now written to on silicon, so its LK-side line references
(`platform/msm_shared/hsusb.c`) are the ones that have been checked against the handset; the others are still
`Image.raw`-only.

## Driver order in the vendor kernel

From the boot log (`capture-20261204/android/dmesg.txt`, kept on nezopt):

1. `msm_nand` at 0xa0a00000 with BCH (probe before everything else; yaffs2 on system/data).
2. `msm_sdcc` (mmc0/mmc1, polling then 4-bit).
3. `mipi_dsi` + `msm_fb` (`FrameBuffer[0] 320x480 size=921600`, HX8357 panel, `msm_fb_pan_display`).
4. `msm_serial` (`console [ttyMSM0] enabled`), GPIO matrix keypad, PMIC/leds, ar6000 Wi-Fi, gc2035 camera.

The module set on the device is tiny (`ar6000`, `test_noncb_oemrapi`); everything else is built in, which is
why the kernel image is the only complete source of driver behaviour.

## Decompilation status

Full decompilation of a 2.6.38 ARM kernel is not in this repo yet. What is here: the raw image, the complete
symbol table, and the recipes above. The per-driver working sets (nand, sdcc, serial, gpio, pmic, dsi) should be
turned into decompiled C one driver at a time, in that order, and committed under `kernel/decompiled/<driver>/`.
