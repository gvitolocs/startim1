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
* **2026-12-05, and this is the usable form of the same command:** `fastboot boot <bootimg>` on a
  71,680-byte build → `Sending 'boot.img' (70 KB) OKAY [0.019s]` / `Booting OKAY [0.004s]` / `Finished. Total
  time: 0.023s`, and the kernel runs **out of DRAM** — it logs, and the log comes back. No NAND write, no
  partition selection; the whole cycle including the trip back to Android is 68–69 s
  (`docs/07-usb-bring-up.md`). `fastboot getvar` is never issued at this handset: it resets the USB stack and can
  brick it, so `18d1:d00d` on the bus is how the boot loader is confirmed.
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

## How to install, and how to get back in (read from source 2026-12-04, none of it observed here)

Three questions that block a `recovery` write, answered from `ebmajor/msm7627a_2038_lk` — **derived from public
source, and the section above already proves this LK deviates from that source, so each is a hypothesis to be
settled by the first attempt, not a fact.**

**Does `fastboot flash recovery` need a signature?** No signature on the write path: `cmd_flash` for `boot` and
`recovery` does `memcmp(data, BOOT_MAGIC, 8)` and fails with `image is not a boot image` if it is absent, and that
is the whole check (`aboot.c:1073-1079`). Authentication lives on the *boot* path,
`if (target_use_signed_kernel() && !device.is_unlocked && !device.is_tampered)` (`aboot.c:518`), and it is shared
by `boot` and `recovery` — the only difference is which partition is read. If the vendor did build with
`_SIGNED_KERNEL`, an unsigned image does not brick anything: `boot_linux_from_flash` returns `-1`, `aboot_main`
falls through to `"Could not do normal boot. Reverting to fastboot mode"`, and the phone shows up on USB as
`18d1:d00d` again. `read_device_info_flash()` finds no `devinfo` partition on this handset, so `is_unlocked` stays
0 — this device cannot rescue itself into an unlocked state.

**How do you get LK to boot `recovery`?** Not through an SD card update, and not necessarily through a key.
`aboot_main` (`aboot.c:1207-1226`) sets `boot_into_recovery` from **`keys_get_state(KEY_VOLUMEUP)` or
`KEY_HOME`**, and from **`check_reboot_mode() == RECOVERY_MODE`** where `RECOVERY_MODE` is `0x77665502`. The latter
is the useful one: `target/msm7627a/init.c:364` reads it out of **`SMEM_APPS_BOOT_MODE`** in shared memory, which
is what the Android side writes on `reboot recovery` — so **`adb reboot recovery` should enter recovery with no
keys and no `misc` write.** The same block sends `KEY_VOLUMEDOWN` and `KEY_BACK` to fastboot, which explains the
earlier observation that "the key combo" landed in a boot-loader-looking screen: that was the down key.
Consequence for the rules in `AGENTS.md`: only `recovery` ever needs writing.

**Can the booted kernel reboot the handset itself (so the RAM console survives)?** Yes, and this is the important
one for a repeatable loop. There is no single reset register on this generation. LK's
`reboot(reason)` is `msm_proc_comm(PCOM_RESET_CHIP, &reboot_reason, 0)` then spin
(`platform/msm_shared/proc_comm.c:287-291`), i.e. an RPC to the modem/RPM over SMEM:

```
MSM_SHARED_BASE 0x00100000            (msm7x27a/include/platform/iomap.h:60)
APP_COMMAND +0x00  APP_STATUS +0x04  APP_DATA1 +0x08  APP_DATA2 +0x0C  MDM_STATUS +0x14
wait MDM_STATUS == PCOM_READY(1); writel(reason, APP_DATA1); writel(PCOM_RESET_CHIP=3, APP_COMMAND);
doorbell writel(1, MSM_CSR_BASE 0xC0100000 + 0x400 + 6*4) = 0xC0100418; spin
reason 0x77665502 -> LK enters recovery;  reason 0 -> LK boots `boot` (Android)
```

The vendor kernel does exactly the same: `msm_pm_restart` at `0xc008fd54` loads the `restart_reason` variable
(`0xc073aca8`) and branches to `msm_proc_comm` at `0xc004bbc0`, and a neighbouring routine issues command **10 =
`PCOM_POWER_DOWN`** — which confirms the two enums line up. Why this matters: a power-button hold is a cold PMIC
shutdown that browns DRAM out, so it destroys the RAM console and makes "the image never ran" and "the log was lost
at reset" look identical. A proc_comm reset is warm, and warm is what `ram_console: found existing buffer` proves
survives. Note `0x00100000` is *below* the handset's `dram` base and `0xC0100418` is far above the 64 MiB device
window, so a kernel that wants either needs a mapping for it.

## Recovery

`283b:2050` is **not** a recovery signature — it is the vendor kernel's own default gadget composition, up before
any init touches it. Observed on the way into Android (`journalctl -k`, 2026-12-05): device 73 at 09:46:10 is
`283b:2050` and device 74 at 09:46:12 is `283b:2051`, i.e. Android's init switched it two seconds later. So a
`2050` on the bus says only "a vendor kernel is up"; it does not say which ramdisk it booted.

Stock recovery has no adbd (UMS LUNs 0 bytes). Menu: "apply update from sdcard".
It verifies whole-file OTA signatures against its own key set and rejects an AOSP-testkey-signed package even
when the footer is byte-correct for 2.3 (see `docs/03-root-diary.md`). `/cache/recovery` is root-only, so the
`--update_package` command file cannot be planted from `shell`.
