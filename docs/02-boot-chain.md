# 02 — Boot chain (Little Kernel), from source and from the device

Source read: `ebmajor/msm7627a_2038_lk` (`app/aboot/aboot.c`, `app/aboot/fastboot.c`, `app/aboot/bootimg.h`),
the closest public LK for this SoC. The vendor's APPSBL bytes were never readable, so treat these as
conventions confirmed by behaviour, not as the vendor's exact binary.

## Handoff to Linux

`boot_linux(kernel, tags, cmdline, machtype, ramdisk, ramdisk_size)` builds ATAGs at `tags`:
ATAG_CORE, ATAG_INITRD2 (if any), `target_atag_mem()` (ATAG_MEM), an MSM partition-table ATAG (`0x4d534d70`),
ATAG_CMDLINE, ATAG_NONE. Then `arch_disable_cache`, `arch_disable_mmu`, `entry(0, machtype, tags)`:
**r0=0, r1=3351, r2=tags**.

LK cmdline on this handset (from last_kmsg): `androidboot.hardware=qcom loglevel=1 androidboot.serialno=MSM7627A
tinboost.lcm_id=NO_ID androidboot.battchg_pause=true androidboot.baseband=msm` — no `console=`, no `mem=`.

`target_use_signed_kernel()` is a build flag (`_SIGNED_KERNEL`); nothing observed on the device proves the
vendor enabled it. `device.is_unlocked`/`is_tampered` live in a `devinfo` partition this device does not have,
so `fastboot oem unlock` has nothing to write (`write_device_info_flash()` finds no partition).

## fastboot command surface

```
fastboot_register("boot", cmd_boot);        // yes: RAM boot works
fastboot_register("flash:", cmd_flash);     // NAND write, boot/recovery only checked for "ANDROID!"
fastboot_register("erase:", cmd_erase);
fastboot_register("continue"/"reboot"/"reboot-bootloader");
fastboot_register("oem unlock"/"oem device-info");
```
USB id `18d1:D00D`, version string `0.5`.

`cmd_boot`: copies `hdr.kernel_size` bytes from `data+page_size` to `hdr.kernel_addr`, ramdisk to
`hdr.ramdisk_addr`, then `boot_linux(...)`. For NAND it uses `page_size = flash_page_size()` (2048 here), it does
**not** take the page size from the image.

Observed on the device:
* `fastboot boot scripts/lucina-startim1.img` (43,008 B, page 2048) → **`Booting OKAY`**, device leaves USB and
  parks (Phase 0, IRQs masked). Hold Power to recover.
* `fastboot boot firmware/boot.bin` (5,505,024 B, the stock image) → `FAILED (remote: 'incomplete bootimage')`.
  The stock image's own sizes (kernel 0x35f3a4, ramdisk 0x275aa) are smaller than the download; the check in
  `cmd_boot` (`page_size + round(kernel) + round(ramdisk) > sz`) should pass, so this LK's `sz`/page accounting
  differs from the public source. Small images boot; large ones are refused. Treat `fastboot boot` as usable
  for images up to a few MB until this is understood — or keep ramdisk small.

## Android boot-image format on this device

Header v0, **page 2048**, `base 0x00200000`:
kernel `0x00208000`, ramdisk `0x1300000` (stock) or `0x04000000` (our choice), tags `0x00200100`.
Stock `boot.bin`: kernel 0x35f3a4, ramdisk 0x275aa, tags 0x200100, page 2048.
Stock `recovery.bin`: kernel 0x35f3a4, ramdisk 0x63357, tags 0x200100, page 2048.

## Recovery

Stock recovery has no adbd (USB `283b:2050`, UMS LUNs 0 bytes). Menu: "apply update from sdcard".
It verifies whole-file OTA signatures against its own key set and rejects an AOSP-testkey-signed package even
when the footer is byte-correct for 2.3 (see `docs/03-root-diary.md`). `/cache/recovery` is root-only, so the
`--update_package` command file cannot be planted from `shell`.
