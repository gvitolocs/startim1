# 11 — `/data`: the only thing that survives the reboot (2026-12-05, 22:26 → 23:40)

Diana's root is a ramdisk. The ARMv7 musl userland is unpacked by the kernel afresh at every boot — ~13 MB of it —
and everything written to `/`, `/tmp` or `/sbin` during a session is gone when the battery comes out. `docs/10`
ended with the boot logic proven on the flash; what it did **not** give the handset was anywhere to put a file.

One partition survives: `userdata`, `mtd12` (`0af00000 00020000 "userdata"`, 183,500,800 B, `docs/01-device.md`).
It is now UBIFS, mounted at `/data`, and it is where the apps, the fonts, the node identity and the update state
live. The formatting step below is the **one** NAND write this area ever took, and it was on the owner's explicit
instruction; everything else in this document is files inside `/data`.

## 11.1 The format, and the two blocks that were already bad

`/sbin/startim1-erase` streamed `mtd12` and erased it block by block, then `ubiattach -m 12 -d 0`,
`ubimkvol /dev/ubi0 -N data -m`, `mount -t ubifs ubi0_0 /data` — all with applets the image already carries, so no
new binary was needed on the handset.

* **1398 of 1400 erase blocks erased and read back blank.** The two that failed are blocks **318** and **522**, and
  they are factory-bad, not this port's doing: `bad_peb_count` under `/sys/class/ubi/ubi0` reads **2**, which is the
  same two, and it still reads 2 after the boots below.
* Live on the handset: `ubi0_0 on /data type ubifs (rw,relatime)`, `df -k /data` → 156432 total / 12284 used /
  139312 free.

## 11.2 What is in it, and what is proven to survive

```
/data/lucina/apps     lucina-app-glass, lucina-shell, lucina-timesync, lucina-tailnet, startim1-input
/data/lucina/fonts    DejaVuSans{,-Bold}, DejaVuSansMono, Lato-{Light,Regular,Semibold,Thin}
/data/lucina/state    tsnx.state — the tailnet node key, 0600, 214 B
/data/lucina/logs     panel.log — the panel's own report, see docs/12
/data/lucina/update   staged/, state, pending — see docs/13
```

The persistence claim is not "the mount worked"; it is a marker read back across reboots:

```
sha256sum /data/lucina/format-proof.txt
e27193b11e61f00eb3fc5b7e4416929f7a57773bdce911513c124befafbb22b5
"userdata formatted Sat Dec  5 22:26:18 UTC 2026 sha-target"
```

That hash is **byte-identical across three cold boots** — the reading above is the third one. All
five apps are still there at their exact sizes. What is *not* proven by it is the filesystem's own bookkeeping:
`df` used/free moved between readings — 12284/139312, then 11320/140276 on a manual mount, then 11324/140272 on the
boot-time mount, then 14900/136692 after the installs and backups went in. The last two agree within 4 KiB; the
first is 960 KiB from them and there is no explanation for that 960 KiB, so **file content and file size are proven
here and UBIFS's allocation accounting is not**.

The node key is seeded into `/data/lucina/state/tsnx.state` by `/init` from the image's own copy, which is what made
the tunnel survive a reboot at all — before this, `/run/lucina/tsnx.state` was tmpfs and the identity died with the
battery.

## 11.3 The apps in it, and the profile the glass decided

Before this, the binaries under `/data/lucina/apps` had been pushed one at a time by hand, from whichever cache
directory was nearest, with nothing recorded about which source produced them. They are now attributed, each
hash-matched on both ends of the cable before it was activated, and a cold boot proves the boot runs *that* file
rather than a copy in `/sbin`:

| installed | bytes | sha256 | provenance |
|---|---|---|---|
| `lucina-app-glass` | 2,989,728 | `b66168e8279d1e4d…` | this tree, `--release` |
| `lucina-timesync` | 353,028 | `30923ca0627a1675…` | this tree, `diana` profile (replacing a 581,368 B `release` build) |
| `lucina-shell` | 3,856,732 | `26900f6cb4c73adb…` | **not from this tree** — see below |
| `lucina-tailnet` | 4,126,732 | `9789b8ee2be9b5da…` | unchanged, no source in this tree |
| `startim1-input` | 371,548 | `c33499e5b759a652…` | unchanged, no source in this tree |

Two of those rows are corrections of an earlier table in the working notes, and both are the kind of claim that
should not have been made the first time. `lucina-shell` does **not** build for
`armv7-unknown-linux-musleabihf` from this tree: three `timespec` sites (`home_feed.rs:1206`, `system.rs:49`,
`main.rs:382`) fail, on `main` as well as on the port branch — the crate's diff against `main` is empty. The binary
in `/data` therefore came from somewhere else. And the guess that the panel already in `/data` (2,989,760 B,
`fa869d79e054f48d…`) came from another worktree's cache is not supported either: it is within 32 B of this tree's
release build, so it was built the same way from substantially the same code.

**The size-optimised profile was tried and cost frames.** The workspace's `diana` profile (`opt-level = "z"`, fat
LTO, `panic = "abort"`, stripped) makes the panel **1,482,892 B**, half the installed binary. It was installed, and
it ran: first frame 1667.8 ms after open, `panel: 300 frames in 44.3 s (6.8 fps)` where the binary it replaced did
300 in 37.0 s (8.1). So 1.5 MB costs about 1.3 fps on the one core already carrying `adbd`, `sshd`, the tailnet
engine and timesync. The `--release` build is what is installed; the smaller one is kept as
`/data/lucina/apps/previous/lucina-app-glass.optz` (`707439b43be9589a…`) in case `/data` needs the space back.

The files every install replaced are in `/data/lucina/apps/previous/`, so a rollback is a `mv` on the handset and not
a rebuild — there is no A/B slot to fall back to (`docs/13` § 13.1). One mechanic makes that possible without a
reboot: **a running binary can be replaced under itself.** While the old panel was live,
`readlink /proc/433/exe` returned `/data/lucina/apps/lucina-app-glass (deleted)` — the process keeps its old inode,
`mv` puts the new name in place, and the supervisor's next try runs the new file.

The check that the boot runs the installed set, taken from the handset on the cold boot after those installs: `ps`
gives `433 root 0:17 /data/lucina/apps/lucina-app-glass --panel /dev/fb0`, `readlink /proc/433/exe` gives the plain
path with no `(deleted)`, and the file at that path hashes `b66168e8279d1e4d…` — the release build from the table
above. (`ps -w` on this handset segfaults, a busybox fault that reads exactly like the panel having died; plain `ps`
shows it alive and painting.)

## 11.4 The bug that cost three flashes was one character

Getting the mount, the key seed and the panel start into the image took three writes to `boot`, and the first two
failed for a reason that was not the boot logic. At uptime 4.06 s, flash 1 (`init=d938eb2c98ac9e93`) printed:

```
LUCINA-DIANA 4.06: data: no userdata partition in /proc/mtd
```

and then did exactly what a missing `/data` was expected to do: the boot-log writer kept the glass instead
of the panel, and the tailnet block was skipped entirely — the engine lives in `/data`, so one failed lookup costs
both the UI and the tunnel.

**The first diagnosis was wrong, and the proof of that is the useful part.** It looked like a race: the partition
*names* in `/proc/mtd` do appear later than the block devices (the boot log lists `mtdblock12 179200` at 3.91 s and
reads eighteen mtd names at 6.29 s), so a bounded wait for the string `"userdata"` was added and flashed
(`init=abdb2114934a2317`). It failed identically, and the new log's timing settled it: `4.06 data: no userdata…`
followed by `4.08 entropy:`. **Twenty `sleep 1` iterations cannot run in 0.02 s** — the wait had exited on its first
test, so the name was there all along. The loop came back out.

The cause was a space where the file has a colon:

```sh
mtdn=$(sed -n 's/^mtd\([0-9]*\) .*"userdata"$/\1/p' /proc/mtd)   # matches nothing
```

against the actual line, byte-dumped on the handset, `mtd12: 0af00000 00020000 "userdata"`. `$mtdn` was always
empty, and an empty `$mtdn` prints "no userdata partition". The lookup for `system` further down the same script
already used the colon form, which is why mounting `/system` for Wi-Fi worked while the data area never did. Fixed,
tested live before rebuilding (`mtdn=[12]`, `ubiattach -m 12 -d 0 /dev/ubi_ctrl` rc 0):

```sh
mtdn=$(grep -m1 '"userdata"' /proc/mtd 2> /dev/null | sed -n 's/^mtd\([0-9][0-9]*\):.*/\1/p')
```

This is also the same mistake as the first of the four bugs in
`docs/09-adb-and-the-two-channels.md` § 9.4 — the field after the colon is the **size**, not the number to
`mknod` with. Two bugs in one file from mis-reading one line of `/proc/mtd` is worth a rule: parse `/proc/mtd` with
the colon, and take the number out of the *label*.

## 11.5 The boot that works unaided

Flash 3, `init=3efd50d147ec090d`, `build=2026-12-05T23:33:51Z`, `git=ec8841f2d`, cold `fastboot reboot`, nothing
typed into the handset afterwards. Build sizes first, because `boot` is 5,505,024 B of partition and the payload
gate is the packer's: **5,277,696 bytes out, 227,328 B of room**, and `lucina-bootimg pack --startim1-payload` is
what refuses anything larger (`docs/05-lucinaos.md`).

```
 5.07  data: ubiattach -m 12 rc=0 ok
 6.09  data: mounted ubi0_0 on /data
 6.11  data: tailnet node key seeded into /data
 6.12  data: ubi0_0 156432 11324 140272 7% /data
11.04  screen: /dev/fb0 held open, backlight re-asserted, splash painted
11.05  screen: Diana's own UI is installed in /data, the log writer stands down for it
11.09  screen: lucina-app-glass --panel on /dev/fb0, three supervised tries, log in /data
14.35  wifi: associated to the owner's AP, wlan0 on the owner's LAN
16.17  timesync: clock set from the LAN's NTP, moved by 471009555 s -- clock now 2026-12-05T23:35:13Z
17.33  tailnet: startim1 registered, no login needed
41.18  selftest: sshd answers (SSH-2.0-Sunset-0.6.0)
```

`41.18` for the selftest instead of the ~13 s of the pre-`/data` boot is the price of the data area: mount, volume
lookup and key seed all happen before the panel and the tunnel. The `471009555 s` is the size of the correction:
nothing on this handset gives Diana a real time at boot, so the clock it starts on reads 2012-01-02 (that offset
computed backwards from the corrected stamp), and `lucina-timesync` from `/data` is what puts it right — which is
also why `docs/13`'s update records treat their date field as a report and never as a rule.

Checked on that boot: `/data/lucina/state/tsnx.state` exists at 214 B / 0600 **on UBIFS**,
`/run/lucina/data-ready` exists, and the panel is running out of the data area rather than `/sbin`.
`no login needed` is the baked node key doing its job; SSH over the tailnet afterwards answers
`uid=0 host=lucinaos`.

## 11.6 `/init`, and how this squares with `docs/10`

Two things in the boot script matter to a reader. `/init` starts the panel with **three supervised tries** and appends
its diagnostics to `/data/lucina/logs/panel.log` rather than to the RAM console, so the frame rate and the geometry
are readable after the fact; and the boot-log writer on the LCD (`lucina-fbtext`, the thing a failed boot is read
by) **stands down when the phone UI is installed**, with `lucina-shell` left as the fallback for an image that
carries the desktop shell and not the phone.

And the apparent contradiction with `docs/10`: that document's finding is that a NAND partition cannot be written
from Linux, and here is a partition formatted and used from Linux. Both are measured, and the difference is which
path did the programming. `docs/10` § 10.2 is BusyBox `nandwrite` — the raw `mtdchar` path, which on this kernel
programs pages whose parity the kernel's own ECC read then rejects with `-74`. Everything in `/data` here went
through the in-kernel UBI/UBIFS path, which asks the driver for its own ECC layout, and its pages **read back
correctly on three cold boots** — which is the whole evidence. The mechanism is not analysed here and cannot be from
userspace on this handset, because there are no OOB ioctls to look at it with (`docs/10` § 10.4). The rule this
leaves is operational: **write flash partitions through LK fastboot; put files in `/data`.**

## 11.7 Not proven

* **`/init`'s supervision of the panel has never been seen to restart it.** The boot-time start is proven (§ 11.5)
  and the *exhaustion* message is proven — `restart lucina-app-glass pid 20355: no supervised try left, reboot to
  pick it up`, seen after `docs/13`'s installs had already spent the tries — but a supervised re-launch itself needs
  a reboot to exercise, which needs another `boot` write, which needs the owner naming that partition.
* **The boot log is still in RAM.** The startup log lives at `/lucina-boot.log` on a tmpfs, so it dies with the
  boot; the fix (the repository's own `RUNDIR=/run/lucina` convention, mounted once before the first writer) is in
  the tree and is not on the handset yet — same gate as above. `/run/lucina/wpa.conf` stays in volatile RAM
  *deliberately*: it holds the Wi-Fi passphrase, so it must die with the battery rather than survive into a NAND
  dump.
* **Two of the five apps have no source in the port tree** (`lucina-tailnet`, `startim1-input`), so the network
  identity and the keypad binary are not attributable to a build.
* `lucina-shell` is installed but **not on the boot path** while the glass binary exists, and its own start from
  `/data` has not been re-tested.
* The **SIM/QMI driver is not written**: `/dev/smdcntl0` still has no reader, and the from-scratch UIM client is
  still only analysed. None of `docs/11`–`docs/14` touches it.
