# 10 — The flash write is a bootloader job (2026-12-05, late)

`docs/09` left one thing open: the boot logic had been proven from a shell that was already up, never as `/init`
running as PID 1 on a cold boot. Closing that meant putting the image on the flash. The owner's instruction was
**"just update diana from diana"** — install it from inside the running system, no button hold.

It is installed and verified. What did not survive the attempt is the idea that a partition can be written from
Linux on this handset. Every measurement below is from the device.

## 10.1 The state before the write

Reached over cable SSH as uid 0, with the older build running:

| | |
|---|---|
| free memory | 131 MB of 155 MB, `/tmp` tmpfs 65 MB available |
| `mtd10` | `00540000 00020000 "boot"` → 5,505,024 B, image is 5,271,552 B |
| `mtd13` | `00700000 00020000 "recovery"` |
| nodes | `/dev/mtd10` = `crw------- 90,20`, `/dev/mtd13` = `crw------- 90,26` |
| writers | `/bin/nandwrite` and `/bin/nanddump` are BusyBox applets; **no `flash_erase*` applet exists**, so `nandwrite` must do its own erasing |

Before changing anything, the partition being overwritten was dumped and taken off the device:

```
nanddump -f /tmp/boot-backup.img /dev/mtd10   → 5,505,024 B
sha256 7bd016531d627e49a49042f0e757c4ce2ddbbf4f3f85902f5edb1462372fe89f
```

copied to the host with the same digest. The new image went the other way with
`ssh root@<rndis-ip> 'cat > /tmp/lucina-diana-new.img'` — `scp` is not available, because our `sshd` ships no
sftp subsystem (`docs/09` § 9.2) — and re-hashed on the handset to
`4b124075f5e76c9ccc22b4b82992a7f0b74e7b745afae5dc98476afc654a34b4`, identical to the host file.

## 10.2 The write said OK and produced unreadable NAND

```
nandwrite -p /dev/mtd10 /tmp/lucina-diana-new.img     → rc 0, last line "Writing at 0x00500000"
```

No erase error, no program error, exit status zero. Then the read-back — the gate that any write here has to pass:

```
nanddump -f /tmp/boot-after.img /dev/mtd10            → rc 0, 0 bytes
dd if=/dev/mtdblock10 bs=2048 count=4                 → I/O error
dmesg: end_request: I/O error, dev mtdblock10, sector 0
       Buffer I/O error on device mtdblock10, logical block 0
       msm_nand_read_oob_dualnandc 5d60000 800 0 failed -74, corrected 0
       msm_nand_read_oob_dualnandc 5d80000 800 0 failed -74, corrected 0
       msm_nand_read_oob_dualnandc 5e40000 800 0 failed -74, corrected 0
       msm_nand_read_oob_dualnandc 6140000 800 0 failed -74, corrected 0
       msm_nand_read_oob_dualnandc 5d40000 0  40 failed -74, corrected 0
```

`-74` is `EBADMSG`: the hardware BCH says the parity does not match the page. Those numbers are absolute NAND
addresses, and adding the partition table up to `boot` gives a start of `0x5d40000` — so they are `boot` blocks 0,
1, 2, 8 and the 4 MB mark. Probing seven offsets across the partition, every ECC-corrected read returned zero
bytes. `dd` from `/dev/mtdblock10` fails at sector 0. Meanwhile `/dev/mtdblock13` — `recovery`, written by LK in
`docs/05` — still hands back `ANDROID!` on its first page, and `boot` itself read back 5,505,024 clean bytes
*before* this write.

So the read path did not change; the write path disagrees with it. **`msm_nand` on this vendor kernel programs the
boot region with ECC that its own read path rejects**, while LK's writer produces pages both can read.

## 10.3 A trap: an empty `nanddump -n` proves nothing

My first conclusion was wrong, and the reason is worth writing down. `nanddump -n` (read without ECC) and
`nanddump -o -n` (spare area) returned a 5,505,024-byte **all-zero** file for `boot`, which reads like "nothing was
programmed". It is not:

```
msm_nand_read_oob_dualnandc: unsupported ops->len, 2048 for MTD_OOB_RAW
```

The driver refuses the request, and BusyBox ignores the refusal, exits 0, and writes its own zero-filled buffer.
The same flags return all zeros for the known-good `recovery` as well — that is how the trap was caught. **A
zero-filled raw dump on this handset is a tool failure, not a flash state.** `-o -n -l 64` is the same story:
2112 zero bytes, rc 0.

## 10.4 The spare area is out of reach, so the write is not repairable

To diagnose an ECC mismatch you need the parity bytes. `nand/startim1-nand.rs` asks the driver for them directly:
a ~250-line dependency-free Rust program, built static for the handset

```
rustc --edition 2021 -O --target armv7-unknown-linux-musleabihf \
  -C linker=rust-lld -C linker-flavor=ld.lld -C link-self-contained=yes \
  -C target-feature=+crt-static -o startim1-nand startim1-nand.rs
```

sha256 `c00f767e4121eaeb32568c4c4938e310738bf5a75b2a4fd29ca46b68b8ad2341`, pushed and re-hashed on the device. It
probes the ioctl numbers rather than trusting a modern header, because `_IOC_SIZE` is part of the number:

```
MEMGETINFO _IOR('M',1,36) = 0x80244d01 → errno 25 ENOTTY
MEMGETINFO _IOR('M',1,32) = 0x80204d01 → rc 0
  type 4  flags 0x400  size 7340032  erase 131072  write 2048  oob 64  ecc 4294967295/0/0
MEMREADOOB _IOR('M',4,16|24|12) → ENOTTY
MEMREADOOB64 _IOR('M',28,24)     → ENOTTY
```

Three things fall out of that. `mtd_info_user` in this tree ends at `eccsteps` (32 bytes; the 4.x struct with
`eccstrength` gets `ENOTTY`). The ECC fields it does carry are the documented junk — `0xffffffff/0/0` — so the
driver tells userspace nothing about its ECC geometry. And **there is no `MEMREADOOB` or `MEMWRITEOOB` at all**:
this `mtdchar` cannot read the spare area and cannot write it either.

That closes the door properly. A mismatched parity could in principle be repaired from userspace by programming the
OOB with the bootloader's own layout, but there is no interface to do it through. **Linux-side NAND writing on this
handset is not merely inconvenient, it is not a supported operation** — and any "update from Diana" installer that
calls `nandwrite` will ship a bricked partition that reports success.

## 10.5 The way in was the failed boot itself

`docs/09` § 9.7 concluded there is no software route into fastboot, and the *deliberate* routes are indeed absent.
Two measured facts change what that means in practice:

1. **`reboot -f` resets the handset.** BusyBox's ordinary `reboot` does nothing at all on this system: it exits, no
   kernel message appears, and the uptime counter just keeps climbing (it was still running 4,529 s later). The
   direct `RB_AUTOBOOT` syscall works.
2. **When LK cannot read the partition it is trying to boot, it enters fastboot on its own.** After the reset, the
   USB descriptor was `18d1:d00d` and `fastboot devices` answered `MSM7627A fastboot` — no hand on any button.

So the recovery path for a bad flash is: `reboot -f`, watch the wire, flash from the boot loader.

## 10.6 The write that worked, and the verification

```
fastboot flash boot out/diana-startim1/lucina-diana.img
  Warning: skip copying boot image avb footer (boot partition size: 0, boot image size: 5271552)
  Sending 'boot' (5148 KB)   OKAY [  1.290s]
  Writing 'boot'             OKAY [  1.015s]
fastboot reboot
```

The warning is fastboot failing to read a partition size over `getvar` — which this handset must not be queried
with at all (`docs/05` BOOT-05) — and is harmless: the data and the parity went in, as the read-back shows. Back
through the ECC path, from the new system:

```
nanddump -f /tmp/boot-verify.img /dev/mtd10              → 5,505,024 B
head -c 5271552 /tmp/boot-verify.img | sha256sum         → 4b124075f5e76c9ccc22b4b82992a7f0b74e7b745afae5dc98476afc654a34b4
```

Same bytes, same partition, same kernel, same read path as § 10.2 — the only thing that changed is who did the
writing. That is the whole finding.

## 10.7 The cold boot, from `/init` as PID 1

From `/lucina-boot.log` on a handset where nothing had been set up beforehand (uptime in seconds; the cable address
the handset gave itself is written `<rndis-ip>`, every other byte is the log as collected):

```
3.90   net before usb: ip6tnl0 lo rmnet0..7 sit0 usb0
3.91   cmdline: androidboot.hardware=qcom loglevel=8 init=/init panic=10 androidboot.serialno=MSM7627A
4.00   fb: /dev/fb0 29:0, 320,1440, 16 bpp, backlight 255/255
6.22   mtd: 18 devices: "MIBIB" … "boot" "system" "userdata" "recovery" "flex" "splash" "misc" "kpanic"
6.30   sd: mmcblk0p1 mounted, log also at /mnt/lucina-boot.log
6.31   usb: adb diag modem nmea rmnet rndis usb_mass_storage
7.18   comp rndis = 1 ok ; usb0 up at <rndis-ip>
7.90   adb: enabling the adb function, 283b:2054 -> 283b:2055 (the host sees a disconnect)
7.95   adb: usb0 re-addressed at <rndis-ip> after the re-bind
8.91   screen: /dev/fb0 held open, backlight re-asserted, splash painted ; lucina-fbtext started
9.08   seed: RNDGETENTCNT 22 bits → 645 bits, random-check passed
12.28  wifi: associated to the owner's AP, wlan0 <static address on the owner's LAN>
12.99  adb: adbd pid 326 is up, holding 2 fd(s) on the gadget device, 0 restart(s) got it there
```

Each of `docs/09`'s four bugs shows up here as fixed, by name: the `b 31 11` node (6.23/6.30), the module load
through `/system/bin/insmod` (the radio enumerates), `chown 1010 /tmp/wpa.conf` (association at 12.28 instead of a
silent `rc 139`), and `chown 2000` on the gadget nodes — **2 fds** is exactly the number the broken block could
never report. Checked on this boot: cable SSH `id -u` = 0, wireless SSH `id -u` = 0 on `2.6.38.6+`, `adb shell` =
`uid=2000 gid=2000`. `/tmp` was emptied afterwards; the RAM copies of the image and the dumps do not survive.

Identity from `/etc/lucina-boot-id`: `init=d6d6c811311b31ac`, `adbd=15d99b757dbcf66f`,
`busybox=b0fd299daa5786c2`, `fbtext=3cec47979f1b8f96`, `git=79d248961`.

A card is now in the slot (`mmcblk0p1`, 61,794,304 KiB — just under 59 GiB, read from `/proc/partitions` on
2026-12-08; the "~31 GB" this line carried was the figure taken the day the card first appeared, and it is not what
the slot holds now — no reason for the difference was measured) where `docs/04` measured both USB LUNs at 0 bytes,
and `/init` mounts it and mirrors the boot log to it.

## 10.8 What this changes for the project

* **Writes go through the boot loader.** No tool in this repo should offer a Linux-side `nandwrite` path for this
  handset. `startim1-flash`'s fastboot transport (`docs/04`) is the right shape, and its allow-set stays
  `recovery`-only until the owner names another partition.
* **Reads are fine.** The ECC-corrected path — `nanddump`, `dd` from `mtdblock*` — is a reliable dump primitive,
  which is what `docs/04`'s whole backup story depends on. Only the write side is broken.
* **`reboot -f`, never `reboot`.** And a bad flash is recoverable by software, because LK yields fastboot when it
  cannot read what it was asked to boot.
* **`recovery` was deliberately left alone.** It still holds the earlier `203e1ed7…` build, so the fallback differs
  from the image under test. Mirroring `boot` into it is one `fastboot flash recovery` away, on the owner's word.
