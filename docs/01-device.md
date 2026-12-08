# 01 — The device

| | |
|---|---|
| Retail | Olivetti StarTim 1 (TIM Italy, July 2013) |
| ODM | Cellon; props `ro.product.brand=TIM`, `ro.product.device=starTIM1` |
| SoC | Qualcomm MSM7627A, Cortex-A5 (`CPU id 410fc051`, part 0xc05), NEON+VFPv3 |
| RAM | 165 MB usable (`Memory: 165MB = 165MB total`) |
| OS | Android 2.3.6 (sdk 10), fingerprint `TIM/starTIM1/starTIM1:2.3.6/GRK39F/9440:user/release-keys` |
| Kernel | 2.6.38.6+ `#1 PREEMPT Sat Jun 8 14:57:28 CST 2013`, gcc 4.4.3, `CONFIG_OF` unset |
| Boot | ATAG handoff, machtype **3351**, LK cmdline has no `console=` and no `mem=` |
| NAND | large-block SLC, page 2048 / OOB 64 / erase 131072, hardware BCH, yaffs2 on system/data |
| USB | vendor `283b:2050` (default composition, up before init) → `283b:2051` UMS+ADB, `283b:2053` kernel diag gadget (read-dead), `18d1:d00d` LK fastboot; this port's Phase-0 gadget `283b:7627` at High speed, one vendor-class interface, bulk in/out 512 (`docs/07-usb-bring-up.md`), and `283b:2054` while Diana's initramfs has the RNDIS function enabled — the host binds `rndis_host` and the netdev is named from a MAC that changes every boot; `283b:2055` is the same link with the **adb** function added on top, which is what makes the vendor `adbd` reachable (`docs/09-adb-and-the-two-channels.md`) |
| Serial | `<serial>` — the unit's own identifier, read with `adb get-serialno` on your machine. It is not
published here, for the same reason `AGENTS.md` keeps addresses out: it names one physical handset rather than
this design |

## Partitions (`/proc/mtd`, all erasesize 0x20000)

| # | name | size (hex) | size | readable by Linux? |
|---|---|---|---|---|
| 0 | MIBIB | 140000 | 1,310,720 | **no** (read() = 0) |
| 1 | SIM_SECURE | 80000 | 524,288 | **no** |
| 2 | QCSBL | 60000 | 393,216 | **no** |
| 3 | OEMSBL1 | c0000 | 786,432 | **no** |
| 4 | OEMSBL2 | c0000 | 786,432 | **no** |
| 5 | AMSS | 1600000 | 23,068,672 | **no** |
| 6 | EFS2 | 800000 | 8,388,608 | **no** |
| 7 | APPSBL | 60000 | 393,216 | **no** |
| 8 | FOTA | 3b40000 | 62,128,128 | yes (all 0xFF) |
| 9 | cache | 3b00000 | 61,865,984 | yes |
| 10 | boot | 540000 | 5,505,024 | yes |
| 11 | system | 8000000 | 134,217,728 | yes |
| 12 | userdata | af00000 | 183,500,800 | yes |
| 13 | recovery | 700000 | 7,340,032 | yes |
| 14 | flex | 6400000 | 104,857,600 | yes |
| 15 | splash | 180000 | 1,572,864 | yes |
| 16 | misc | 100000 | 1,048,576 | yes |
| 17 | kpanic | 100000 | 1,048,576 | yes |

Partitions 0–7 are on the boot/modem NAND region; the apps kernel registers the mtd devices but every read
returns 0 bytes (`mtdblock7` gives `I/O error`). They can only be reached from LK/modem code, not from Android.

## Physical memory map (`/proc/iomem`, selected)

```
00200000-0a6fffff System RAM
0a700000-0a73ffff ram_console
a0000000-a001ffff kgsl-3d0
a0200000-a0200fff msm_serial_hs.0
a0300000-a0300fff uartdm_resource
a0400000 msm_sdcc.1   a0500000 msm_sdcc.2
a0800000 msm_hsusb
a0a00000 msm_nand_phys  a0a40000 nandc01  a0a80000 nandc10  a0ac0000 nandc11
a1100000 mipi_dsi
a1200000/a1280000/a1300000/a1380000 qup_i2c
a9a00000 msm_serial.0   a9d00040 led-gpio-pdm
aa200000 mdp
```

## Kernel config highlights (`/proc/config.gz`)

`CONFIG_PERF_EVENTS=y` (`perf_event_paranoid=1`), `CONFIG_MODULES=y`, `CONFIG_DEVKMEM=y`, `CONFIG_KALLSYMS=y`,
no SELinux, `CONFIG_WATCHDOG` **not set**, `CONFIG_ANDROID_BINDER_IPC/LOGGER/ASHMEM=y`, `MMU=y`, `CPU_V7=y`.
`/proc/kallsyms` is world-readable (`kptr_restrict=1` zeroes addresses for non-root; full table captured in
`kernel/kallsyms.txt`). `/proc/kcore` does not exist; `/dev/mem` and `/dev/kmem` are `0600 root`.

## Interesting device nodes

| node | mode | note |
|---|---|---|
| `/dev/diag` | `crw-rw-rw-` | **the root primitive** (CVE-2012-4220) |
| `/dev/kgsl-3d0` | `crw-rw-rw-` | unused by us (kgsl LPE family exists, not needed) |
| `/dev/graphics/fb0` | `0660 root:graphics` | shell has gid graphics |
| `/dev/mtd/mtdN`, `/dev/block/mtdblockN` | `0600 root` | readable only as root |
| `/sys/kernel/debug/` | listable by shell | clock tree, gpio, pmic, kgsl, smd (read-only) |

## Accessory facts

* 58 GB microSD in the slot (vfat, mounted `noexec` at `/mnt/sdcard`; `/sdcard` symlink).
* KingRoot artefacts are installed: `/system/xbin/ku.sud`, `/system/xbin/sutemp` (setuid root), `/system/xbin/su ->
  ku.sud`, and `/system/etc/install-recovery.sh` starting `ku.sud -d`. The KingRoot app itself is absent.
