# AGENTS.md — startim1

Directives for AI agents working on this repo. Read `README.md` first; details in `docs/`.

## Ground rules

1. **Never flash, erase or write a NAND partition** unless the owner explicitly asks for that exact write in
   the current conversation. The device has no public firmware; a bad write is unrecoverable.
2. `fastboot boot <img>` (RAM only) is the safe way to run code. It is supported by this LK (`Booting OKAY`).
   A Phase-0 run now asks the modem for a warm reset and comes back by itself; since `boot` holds Diana it returns
   to Diana, not Android. If the handset instead parks with a dark screen, hold Power ~10 s.
3. Root is per-boot and comes from CVE-2012-4220 (`/dev/diag`); the diag counter saturates at `0xffff` and
   only resets on reboot. Write halfwords in ascending value order, one boot per exploit run.
4. Never touch `boot`, `system`, `EFS2`, `MIBIB`, `AMSS`, `APPSBL`, `OEMSBL*`, `QCSBL`, `SIM_SECURE`.
   The only partition this project may ever write is `recovery` (7,340,032 B) — and only with the owner's go-ahead.
   `boot` was written on the owner's explicit instruction on 2026-12-05 (twice: the flashed update, and the
   bootloader write that made it bootable); that permission does not carry over.
   **Writes go through LK fastboot, never through Linux** — `nandwrite` from a running system exits 0 and leaves the
   partition uncorrectable, and this kernel exposes no OOB ioctls to fix it
   (`docs/10-the-flash-write-is-a-bootloader-job.md` §§ 10.2–10.4).
5. The recovery's OTA signature check cannot be defeated with the AOSP test key. Do not retry it.
6. Wi-Fi and the LCD are now **durable in `boot`, as of 2026-12-05**: `/init` brings up the AR6003, associates, and
   paints the splash on a cold boot with nothing set up beforehand (`docs/10` § 10.7). Before that they were
   RAM-only by design (`docs/08-wifi-and-panel.md`), and the re-run script still works if you need it after a boot
   where a block failed. `recovery` still holds the earlier build, deliberately.
7. The only thing that survives a reboot is **`/data`** — UBIFS on `userdata`, holding the apps, the fonts, the node
   key, the panel log and the update state. The rootfs is a ~13 MB ramdisk the kernel unpacks afresh every boot
   (`docs/11-data-the-only-thing-that-survives.md`). Changes that must persist go into `/data/lucina/apps`.
8. **The app updater never writes flash, and do not give it a way to.** `lucina-appupdate` opens no MTD device, never
   runs `fastboot`, and refuses any bundle carrying a `Kind::Partition` member in `make`, `verify`, `check`, `stage`
   and `install` alike, before a byte is written; its only writes are under `/data/lucina` and markers in
   `/run/lucina` (`docs/13-an-app-update-system-that-never-writes-flash.md` § 13.1). Its exit codes are part of the
   contract: 0 did what was asked, 1 refused, 3 nothing is pending.
9. **The screen is darkened by writing `/sys/class/graphics/fb0/blank` — `4` = lcd off, `0` = lcd on — and the lamp is
   a *separate* node that this does not switch.** `FBIOBLANK` is deliberately not used: opening `/dev/fb0` and the last
   close of it are themselves `lcd_on` / `lcd_off` events, so the ioctl fights the panel's own handle and blanks the
   glass when a process exits. The blank node **reads back empty**, so state is kept by writing, not by `cat`. There is
   no backlight *class device* — `/sys/class/backlight` exists but is **empty** — and the brightness is the *leds*
   device `/sys/class/leds/lcd-backlight/brightness` (`max_brightness` 255), which **does** drive the lamp: **a `blank`
   leaves it burning**, so standby writes `4`/`0` to `blank` and then `0`/the-level to the lamp — the level being
   `/data/lucina/settings/brightness` as a percent of the node's own `max_brightness`, full unless someone changed it —
   with the lamp last in both
   directions, **one write per edge, never the same state twice**. The pin lags a write by ~0.1 s, so let it settle
   before sampling; `/sys/kernel/debug/gpio`'s `gpio-96 (lcdc_bl_en)` is how you check the pin, and the `brightness`
   attribute by itself is not evidence about light. And **there is no page flipping on this kernel**:
   `FBIOPAN_DISPLAY` returns `EINVAL` although the driver reports three pages of 480 lines and `ypanstep 1`, so no code
   or plan may assume a flip makes a partial write safe
   (`docs/16-the-standby-light-that-stayed-on.md` §§ 16.3–16.6, which is what corrected this rule;
   `docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` §§ 15.1, 15.5; corrects `docs/14` § 14.2).

## Quick recipes

Build the root exploit (host, NDK):
```
~/Android/Sdk/ndk/27.0.12077973/toolchains/llvm/prebuilt/linux-x86_64/bin/armv7a-linux-androideabi21-clang \
  -O1 -no-pie -o diagexp2 tools/diagexp2.c
adb push diagexp2 /data/local/tmp/ && adb shell chmod 755 /data/local/tmp/diagexp2
adb shell /data/local/tmp/diagexp2            # writes modprobe_path, triggers, runs /data/local/tmp/r as root
```
Then everything in `/data/local/tmp/r` runs as uid 0, e.g.:
```
#!/system/bin/sh
/data/local/tmp/dump-rs > /data/local/tmp/dump.log 2>&1
```
and trigger with `tools/trigger.c` (execs a `ff ff ff ff` file).

Dump the NAND (as root): `tools/dump.rs` → `rustc --target armv7-unknown-linux-musleabihf -C linker=arm-linux-gnueabihf-gcc`.

Build and boot LucinaOS Phase 0: `scripts/pack-startim1.sh`, then
`adb reboot bootloader && fastboot boot out/startim1/lucina-startim1.img`. **`adb reboot bootloader` is an Android
route**: with Diana in `boot` there is no *deliberate* software way into LK from a healthy system (no
`/proc/sys/kernel/restart_cmd`, no `kexec` in the kernel image, no `PCOM_RESET` to boot-loader mode), so reach the
boot loader by holding **Power + Volume Down**. Measured exception: `reboot -f` (plain BusyBox `reboot` does nothing
here) resets the handset, and if the partition LK tries to boot is unreadable it enters fastboot on its own
(`docs/10-the-flash-write-is-a-bootloader-job.md` § 10.5). **Never write a NAND partition from Linux** —
`nandwrite` exits 0 and leaves the pages uncorrectable, and this kernel has no OOB ioctls to repair it
(`docs/10` §§ 10.2–10.4).

Wi-Fi, RAM-only, re-run after every boot (prints the SSH address; the passphrase never lands in this repo):
```
SSID="<your SSID>" PSK="<your passphrase>" WIFI_IP=<a free address on your network> WIFI_GW=<that gateway> ./scripts/startim1-wifi.sh
```
It mounts `/system` read-only, loads `librasdioif.ko` then `ar6000.ko` — the AR6003 does not enumerate on `mmc1`
until that second `insmod` — starts `wpa_supplicant -D wext` with a config that has **no** `ctrl_interface` line
(any `ctrl_interface` crashes or fails here) and that the supplicant's own uid can re-open (**owned by 1010**: the
vendor build drops to uid 1010 before the second open, and a root-owned 0600 config segfaults it, `rc 139` —
`docs/09-adb-and-the-two-channels.md`), switches power management off (132 ms → 2.3 ms), and pins the WLAN
host key by comparing it against the one already trusted on the cable.

Put a picture on the LCD — and keep it there:
```sh
dd of=/dev/fb0 bs=307200 count=3 < image-565.raw     # 320x480 RGB565 LE, 3 pages of 307,200 B
setsid sh -c 'exec > /dev/fb0 2>/dev/null < /dev/null; while :; do sleep 3600; done' &
```
Without the second line the panel goes dark: `msm_fb` runs `mipi_hx8357_lcd_off` when the last opener closes the
device, and `blank`, `state` and the backlight attribute all still read as if nothing happened — the attribute reads
`255` because none of this touches the lamp, which is **still burning behind the dark glass**
(`docs/16-the-standby-light-that-stayed-on.md` § 16.3: `/sys/kernel/debug/gpio`'s `gpio-96 (lcdc_bl_en)` says
`out hi`). To darken it deliberately, without disturbing whoever holds `/dev/fb0`, write the sysfs nodes —
`echo 4 > /sys/class/graphics/fb0/blank` (lcd off, 160 ms) and then
`echo 0 > /sys/class/leds/lcd-backlight/brightness`; on the way back in, `echo 0` to `blank` (ili9487 reset + lcd on,
430 ms) and only then `echo 255` to the lamp — never `FBIOBLANK`, and never believe a `cat` of either node
(`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.1,
`docs/16-the-standby-light-that-stayed-on.md` §§ 16.3, 16.6).

Change what the running panel does with the glass, from ssh, with no restart — the panel re-reads these once a second:
```sh
cat /data/lucina/settings/screen-off /data/lucina/settings/brightness   # minutes; percent of max_brightness
echo 40 > /data/lucina/settings/brightness    # the node becomes max_brightness * 40 / 100 = 102 here
echo 3 > /data/lucina/settings/screen-off     # dark after 180 s of no touch; 0 is never
```
Both files live on `/data`, which is UBIFS and survives a reboot, and the **panel creates them** on its first run
because no part of the boot does (`docs/17-the-setting-nobody-could-write.md` §§ 17.1, 17.2). Writing 0 to the setting
is not dark: the setting is clamped to 1..100 and standby owns the bottom. `--screen-off`/`--brightness` on the panel's
command line pin their knob for that run — `/init` starts it with neither, so on a handset the files decide.

Update the apps in `/data` (never a partition; `docs/13` for the guards and the verbs):
```sh
lucina-appupdate make --out out/diana-N.star1 --serial N --version V \
  lucina-app-glass=<armv7 build> lucina-appupdate=<armv7 build>
lucina-appupdate push --ssh root@<handset> out/diana-N.star1     # hashes on the handset before it stages
lucina-appupdate status                                          # 0 did it, 1 refused, 3 nothing pending
```
`push` is `ssh 'cat > file'` because there is no sftp/scp subsystem; `--remote-bin` is run, never replaced. The tap
route is the same staged bundle: the glass card took a touch at **device** px 160,428 (= 240,642 dp) on the serial-13
build, whose k was 0.667 — since serial 14 the page is 360 dp at 0.889 px/dp, so re-measure a coordinate before
trusting the dp side of it (`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.2). **A repeated install is
not harmless**: installing the serial that is already installed can leave
`/data/lucina/apps/previous/lucina-app-glass` holding the *new* bytes, which is what happened at serial 19 — the copy
beside the app is a slot, not a promise. Since serial 25 the tool stops trusting it: `rollback` hashes both
candidates (`apps/previous/<name>` and `update/staged/<target>/<name>`) against the target serial's record and restores
from whichever proves, `status` prints the source it would actually use instead of a sentence about the state file, and
`rollback --check` answers *"can this handset go back, and from where"* while writing nothing. Ask that before
promising a rollback, and ask the phone rather than the documentation
(`docs/18-the-average-was-the-bug.md` § 18.11, `docs/25-what-a-rebuild-is-not-and-a-rollback-that-read-its-own-source.md`
§§ 25.2–25.4). What is still true: **a payload that was never kept is gone** — serials 17 and 18 cannot be rebuilt
byte-for-byte (386,047 bytes from the first at `0x20` away from the installed file, from a toolchain nobody recorded),
so `update/staged/<serial>/` is the archive and a bundle must not claim a serial whose bytes it cannot prove.

**Build the panel `--release`, and the daemons `--profile diana`.** Same code, same phone, three runs: a drawing tick
of 44.73 ms against `diana`'s 52.66 (+18 %), its worst 87.16 against 162.92 (+87 %), a warm first frame 30.87 ms against
66.32 — at **identical 118,810 px per tick**, so it is 377 ns/px against 443 and not a behaviour change
(`docs/26` § 26.1). `opt-level = "z"` buys 1.6 MB the panel does not need and spends milliseconds a finger sees. Both
suites pin the size beside the digest so the next hand that reaches for the tidy profile meets a failing step.

**After an install, before believing one `log` step, ask the running panel where its output goes:**
```sh
readlink /proc/<panel pid>/fd/1     # must be /data/lucina/logs/panel.log
```
Since serial 28 the updater hands that path to the process it starts, because for two releases it started the panel on
`/dev/null` — the screen came back fine and every `log` assertion in `startim1-glass.suite` was reading a file the
running panel had never written (`docs/26` § 26.4). A tail that changes proves the file is alive, not that it belongs to
the thing under test. **And release *N* runs release *N*−1's restart code** — the updater doing the restart is the one
already in memory — so a spawn-path fix is proven by the *next* install or by a rollback round trip, never by its own.

**Run a suite with `--report`, never through `tee`**: this busybox has no `/bin/tee` in its PATH, and a run piped
through a stream that dies prints cases with no tally, which reads as a short suite. `lucina-apptest run <suite>
--report <path>` writes the transcript on the handset and `<path>.rc` the exit code, so `push` reads both back and says
*incomplete* when the summary line is absent (`docs/26` § 26.6).

**Push it from `scripts/apptest.sh`, not from whatever `lucina-apptest` is lying around** (the script is in the port
worktree, not committed here). On 2026-12-09 a host binary older than the report behaviour composed the remote
command line, so the handset ran `run <suite>` with no `--report` on it: 17 of 23 cases streamed, nothing was written on
the phone, and the transcript beside the run kept the mtime of a seven-hour-old red run — a run with no record is
indistinguishable from a run in progress (`docs/19` § 19.8). The script builds the host and armv7 images from the tree it
stands in, probes the host image by *handing it the flag and reading what it says* — and the armv7 one too, under
`qemu-arm`, whenever it is installing one — then runs the verb. A check inside the tool cannot replace that, because the
stale binary is the one doing the checking.

Inject a touch, and read it back from the receiving end (`docs/12` § 12.5 — an `Ok` write proves nothing). Built from
`crates/lucina-app/src/bin/lucina-sendkeys.rs` for armv7, copied in the same way as any file (`ssh root@… 'cat >
/tmp/lucina-sendkeys'`, then `chmod 755`):
```sh
/tmp/lucina-sendkeys --dev /dev/input/event1 --echo touch:160,428
/tmp/lucina-sendkeys --dev /dev/input/event1 --echo touchup   # ABS_MT_TRACKING_ID=-1, not a bare SYN
```

Benchmark the panel — one panel at a time, and never believe a frame-rate average:
```sh
/data/lucina/apps/lucina-app-glass --panel /dev/fb0 --screen-off 0    # standby must not dim a measurement
/tmp/lucina-sendkeys --dev /dev/input/event1 --gap 30                 # 380 touchmoves (wiggle), 5 swipes (swipe)
ssh root@<handset> 'for p in /proc/[0-9]*; do [ -e "$p/exe" ] || continue; case $(readlink "$p/exe") in *app-glass) basename $p;; esac; done'   # exactly one pid
```
Three passes: **rest** (15 s untouched), **wiggle** (one press plus 380 `touchmove`s across the action row — pointer
motion, no page turn), **swipe** (5 full-width swipes alternating direction, 18 s). The report line is a distribution
now — seven buckets (`FRAME_BUCKETS = [8, 16, 25, 33, 50, 100]` ms), `worst`, and `over` (frames past the 33.3 ms
deadline) — counting only frames that **drew**, and never `--verify` frames, because the readback is a whole-page copy
that would swamp the histogram and look like stutter (`docs/18-the-average-was-the-bug.md` § 18.1). Two traps, both
measured the hard way. **A second panel on the handset invalidates every number**: the first run of this benchmark was
discarded because a `kill` was typed outside the `ssh '…'` quotes, killing host PIDs and leaving the supervisor and its
panel drawing underneath the binary under test (§ 18.9 — hence the running-panel check in the same command, and the
script taking the binary and the log directory as arguments so an A/B cannot share a directory; that check is
`ls -l /proc/[0-9]*/exe | grep -c app-glass`, because **this image has no `pgrep`**). And **`worst` is not smoothness,
and a report line cannot tell you which frame it was.** § 18.12 used to explain the ~400 ms as the first paint building
the blurred backdrop and the "515–1382 ms" swipe outliers as a turn to a screen whose plates were never built: neither
attribution had an artifact behind it — § 18.7's table has no `worst` column, those two ranges appear nowhere in the
repo as data, and the pass that produced the outliers is *defined* by the cause it was cited proving. The measured
version is `docs/21` §§ 21.4 and 21.8: a turn's opening tick is 385–408 ms entering a page that has a backdrop and
56 ms entering one that does not, which is a controlled difference with both cases named, and baking the photograph on
an idle tick takes it to 46–48 ms **on the handset** (`docs/21` § 21.8's table is a handset run; where `docs/21`
§§ 21.1–21.5 use the host-only instrument, its § 21.6 says so). **And `/proc/loadavg` is not a busyness signal on this
handset**: it reads ~8 while the panel sits at rest because the vendor platform's own clients are parked in `D` — 8
tasks in `D`, 1 in `R`, 93 in `S`, one core, and 10 s of `/proc/stat` showing 33 jiffies user + 85 system against 866
idle, i.e. 11.8 % busy. So never argue a frame cost from a load average, including the 8.15 that used to be quoted as
the price of holding the retained canvas (`docs/14` § 14.4). To
compare serials without a rebuild, the earlier bundles used to sit in `/data/lucina/update/staged/` on the handset —
that is how the serial 17/18/19 table was produced. **Since 2026-12-08 that route holds serials 19, 23 and 24 only**:
`/data` was pruned from 38,260 to 119,916 KiB free, and serial 17's payload exists nowhere any more, so a table for
17 or 18 means rebuilding those trees and hoping the digest comes out the same. Run
`/data/lucina/apps/lucina-appupdate status` — it prints `staged serials:` — before proposing an A/B against a staged
release, and note that a suite asserting on files under `/data` keeps those files: `startim1-appupdate.suite` names
two bundles in `incoming/`, and clearing that directory took them.

## Where the truth is

* Device facts: `docs/01-device.md` (from `/proc/mtd`, `/proc/iomem`, `/proc/config.gz`, dmesg).
* Boot format: `docs/02-boot-chain.md` (page 2048, kernel `0x00208000`, tags `0x00200100`, ramdisk `0x04000000`).
* Kernel symbols: `kernel/kallsyms.txt`; image base `0xC0008000` in `firmware/Image.raw`.
* Root evidence: `docs/03-root-diary.md` (`uid=0(root) gid=0(root)` output included).
* **No addresses ever.** `<rndis-ip>` is the handset's own address on the USB RNDIS link — read it with
  `ifconfig usb0` over `adb shell`; `<wifi-ip>` is the address you gave it on your network; `<host-ip>` is one
  you put on the host side of that link yourself. If a document appears to need a literal address, it needs this
  line instead. **No serial either**: `adb devices` output is quoted as `<serial>` (`docs/01-device.md`,
  `docs/09` § 9.2) — read yours with `adb get-serialno`. An identifier and an address are the same kind of leak:
  both describe one physical unit a stranger happens to own.
* The shell today is **two shells, both on the cable and one over the air**. `ssh root@<rndis-ip>` — Diana's
  `lucina-sshd` on the RNDIS link, uid 0 — is the root channel; its host key is
  `SHA256:hEJpSwY/7zhlqD0XZhHEu1tX+PoY/NbuHd30gSSoY1A` (ed25519, measured 2026-12-05, and the same bytes answer on
  the Wi-Fi address, which is how a new interface gets trusted without `StrictHostKeyChecking=no`). `adb shell` also
  works now — the handset's own vendor `adbd`, uid 2000 — and it is the **only** cable shell on macOS, which has no
  RNDIS host driver. Root is still SSH; adb is a `shell`-user channel.
* adb and the live Wi-Fi bring-up: `docs/09-adb-and-the-two-channels.md` (the `283b:2054 → 2055` composition change,
  why an `adbd` that is *running* proves nothing while an open `/dev/android_adb` fd does, the `chown 1010` that the
  vendor `wpa_supplicant` needs) and `docs/10-the-flash-write-is-a-bootloader-job.md` (the image on the flash, the
  `nandwrite` ECC trap, and LK offering fastboot by itself when a boot partition cannot be read).
* Panel and Wi-Fi: `docs/08-wifi-and-panel.md` (framebuffer geometry, RGB565, the lcd-off-on-last-close rule;
  AR6003 module order, the three ways this `wpa_supplicant` dies, why the address is static and changes each boot).
* The data area and the boot that mounts it: `docs/11-data-the-only-thing-that-survives.md` (UBIFS on `userdata`,
  the marker byte-identical across three cold boots, the apps and their profiles, the `/proc/mtd` colon bug and the
  race diagnosis that was wrong, the working unaided boot).
* The glass and the finger: `docs/12-diana-on-the-glass.md` (density 480 dp wide at 0.667 px/dp and why — superseded
  by 360 dp at 0.889 px/dp since serial 14, `docs/15` § 15.2; the
  byte-identical host/handset renders; `event1 ms-msg20xx`, `EV=9`, slot-less MT, 16-byte records; **the six evdev
  rules**; the sticky-axis and latched-`tracking` defects and the tests that hold them; device px vs dp).
* Updates: `docs/13-an-app-update-system-that-never-writes-flash.md` (verbs and exit codes, the `Kind::Partition`
  refusal and its test, key id `1917f5ee6197c1fd` with `product startim1` and the 23-character name gate, the inode
  measurement behind the atomic replacement path, the install that killed itself, five installs including three by
  tap, the `EPIPE` `Aborted`).
* Frames: `docs/14-from-6-5-to-29-7-frames-per-second.md` (`FB_WAITFORVSYNC` absent and MIPI_DSI/MDP not ticking, so
  `TICK` is the frame clock; 5 ms of write against ~154 ms of raster (a whole-page raster is priced at 36–44 ms by
  `docs/21` § 21.2 on a later build, and nothing in the corpus reconciles the two — read 154 as the serial-14 frame
  minus its write, not as a constant); `regions.rs` and `pace()`; and the load average it **does not** cost — the 8.15
  quoted there is the vendor platform's `D`-state clients, per the benchmark rule above; and why the GPU is not a
  route here. Its § 14.2 panning premise is **retracted** — see `docs/15` § 15.5. Its
  per-frame figures are **averages**, which is what `docs/18` § 18.1 exists to replace).
* The 360 dp phone and the dark glass: `docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` (`DESIGN_W = 360.0`,
  0.889 px/dp, `Stage::phone` with fewer elements; the `lucina-standby` seam in `screen.rs` and the three rules that
  make it correct; `blank` takes `4` and `0` and reads back empty; the serial-13/14/15 measurement table, including
  the two ways those numbers are easy to misread; `FBIOPAN_DISPLAY` = `EINVAL`; and what is explicitly not claimed —
  motion still costs 25–45 ms a frame, and `/init` is not supervising the panel on this boot).
* The standby light that stayed on: `docs/16-the-standby-light-that-stayed-on.md` (how to read the **running** kernel
  with no `/dev/mem` node — `mknod /tmp/mem c 1 1`, `/proc/kallsyms`, `dd`, `arm-none-eabi-objdump --adjust-vma`,
  plus the nearest-symbol caveat that makes a long call list untrustworthy; `mipi_hx8357_lcd_off` proved not to call
  `mipi_hx8357_set_backlight`; `/sys/kernel/debug/gpio`'s `gpio-96 (lcdc_bl_en)` as the only instrument on this
  handset that reports the lamp, and the four that do not (empty `/sys/class/backlight`, an outward-facing lux sensor,
  a ~215 `current_now`, a `led-gpio-pdm` register that refuses to be read); the swallowed-write reading that was
  really a ~0.1 s pin lag, and the machinery deleted because of it; serial 16's two-node `Glass` and its four tests).
* The setting nobody could write: `docs/17-the-setting-nobody-could-write.md` (`/data/lucina/settings` is created by
  **no part of the boot**, so the saved idle-minutes setting was unreachable rather than ignored and the panel now
  publishes the two numbers it runs; brightness as a percent of the node's own `max_brightness`, read at open rather
  than assumed; 1..100 with standby owning 0 and the wake returning the setting, not 255; a change made while the
  glass is dark waiting for the wake; the once-a-second latch, and a command-line flag pinning its knob; serial 17,
  and the fact that a quarter of the register is not a quarter of the light).
* The animation benchmark and the three costs it found: `docs/18-the-average-was-the-bug.md` (the **averages were the
  bug** — a mean hides a tail, so `Stats` grew `FRAME_BUCKETS`, `ms_worst` and `over`, sampled on drawing frames only
  and never on `--verify` ones; rest / wiggle / swipe with `--screen-off 0`; the blend tables rebuilt for every row,
  memoed to 22.4 → 2.7 ns/px bit-identical; `Tick.pointer` stopping an event from arming the whole page (72.9 % →
  56.4 % of it); and a frame costing **bytes moved** rather than pixels touched (a drag's write 13.66 → 5.56 → 3.75 ms
  while its pixel count stopped mattering); the clip test whose sentinel rows catch what no screenshot ever could; the
  serial 17/18/19 A/B where the tail moves and the mean does not; the discarded first run and the one-panel rule that
  came from it; serials 18 and 19 with the previews unchanged; the `previous/` rollback bug, open here and closed in serial 25; and what is
  still slow — 54 of 411 drag frames and 136 of 253 turn frames still miss 33.3 ms).
* The suite that runs on the handset: `docs/19-a-test-suite-that-runs-on-the-phone.md` (`lucina-apptest`: seventeen
  step verbs — the number `explain` prints, read off the same table the parser uses — an interpreter shipped as a
  static armv7 binary, `push` verifying its own digests on the far side; a suite can never name a flash write, `write`
  reaches settings only, a step is `execve` and not a shell; the report keeps
  going after a failure and carries the measurement in the line; `known-fail` prints `FIXED` when a parked bug dies).
  Two things it settled: **the panel's `frames` counter is loop ticks, not drawings** (`frames += 1` above the
  `rects.is_empty()` continue, `report()` below it), so every `fps` in `docs/14`–`docs/18` includes the ticks that
  drew nothing and a watched case gets no block at all (16/60/400 keys → 0, 250 keys → 1); and **a `key:` injected on
  the digitiser is swallowed without an error**, because `event1` is `EV=9` = `EV_SYN|EV_ABS` with no `EV_KEY` bit.
  **The keypad is three nodes, not one** (`docs/26` § 26.2): `event2` `7x27a_kp` claims 102 HOME / 139 MENU / 158 BACK /
  217, `event3` — same name, disjoint mask — claims 114/115 volume, and `event6` `7k_handset` alone claims 116 POWER.
  The kernel drops an injected code the target node does not advertise and `write()` still returns the byte count, so
  **an injection aimed at the wrong node is silent, and a suite step can be green on that silence**; aim each code at the
  node whose `B:` mask holds it and read it back with `lucina-sendkeys --echo`.
* Serials 20–22, the other lamp and the copied turn: `docs/20-the-second-lamp-and-the-turn-made-of-copies.md`. Three
  things it settles, and each one changes what a next step may assume. **The keypad lamp is a second PMIC channel**:
  `/sys/class/leds/keyboard-backlight` is reached by neither `fb0/blank` nor `lcd-backlight`, so `screen.rs` owns both
  nodes and standby writes both with the same fraction of each node's own `max_brightness` — `255`/`255` awake,
  `0`/`0` ninety seconds later is the suite case, and rule 9 above is two lamps, not one. **`ticks`, `dark` and `drew`
  are the report now**, on a window of 5 s lit / 60 s dark rather than every 300 counted frames, so `frames` and every
  `fps` in `docs/14`–`docs/19` is a loop-tick rate and only `drew` can say "no picture was made" without also saying
  "the panel hung" — assert draws, never frames, and a `panel` step reads the newest window closed since the case
  opened it, not the newest line in the file. **A page turn is composed with `paste` row copies, not `blit`**: the
  core's `Transition::compose` costs 500–690 ns per destination pixel — an SDF corner and a bilinear resample — for two
  full 153,600 px pages every frame, which is **155 ms of mechanism on a device with a 33 ms tick**: that figure is
  `blit`'s rate applied to two whole pages, the price of composing a moving page at all, and there is no `rad = 0` fast
  path so even a flat slide pays it. It is **not** a measurement of the four decorations — zoom-out, drift, leading
  shadow, rounded edge — whose share was never isolated (`docs/20` §§ 20.3 and 20.7); they were removed, not made cheap.
  With the copied turn gone the handset runs 18.4–22.2 fps at 36.24–44.39 ms instead of
  4.1–4.6 fps at 200.36–236.22 ms. What is left of a turn is ~46 ms, ~39 ms of it rasterizing the arriving page, and
  `--panel-parts` on the handset prices it: settled areas pay shadow-and-blit rates (`stack` 32.04 ms at 747.2 ns/px,
  the 0.7%-of-a-page `clock` at 1,395 ns/px against a `fill_rrect` at 45.9), which is `lucina-glass` work and is not
  fixed by another composition trick in `lucina-app-glass`. One correction for anyone reasoning about this board:
  `/proc/cpuinfo` reads `CPU part : 0xc05` with `vfp edsp thumbee neon vfpv3`, so the Cortex-A5 **has** a
  floating-point unit — software-float fixes are the wrong target, and "ARM76" is not this chip.
* **Every animated element is priced, and two facts change what a next step may assume**:
  `docs/21-an-inventory-of-motion-and-the-400-ms-first-tick.md` (`--panel-anims`, twelve elements plus a turn, a wake
  and the card, through the panel's own `Composer::frame`). **At rest nothing repaints** — 16/16 idle tails, 0 px of
  `EveryFrame` areas, `0 of the 6 frames drew, 0.00 ms` in a dark window — so never chase standby or the dirty-region
  hash for lag: it is in motion only. **A turn's first tick was a blur, and the bake now sits on an idle tick**
  (`docs/21` § 21.8): `Backdrop::ensure` used to make a page's photograph *and* its blurred copy (259.384 ms,
  1688.7 ns/px — 6.7× a whole page raster) inside that frame, which is where the 385–408 ms opening tick came from.
  Baking on a still tick takes a turn's first frame to 46–48 ms and its worst tick to 68–88 ms — **on the handset**,
  which is what `docs/21` § 21.8 prints above the table (`docs/21` §§ 21.1–21.5 are the host-only instrument, and
  § 21.6's limits say so; an earlier version of this line called § 21.8 a host path, which is wrong), and
  **serial 24 is installed** (`docs/22`), where the same measurement on the glass is a worst frame of **54.5/59.4 ms**
  with **0 frames over 100 ms** during turns — against serial 23's 125–162 ms plus a 385–408 ms opening tick. Two
  things survive it: the cold wake
  and a process's first frame stay ~380 ms — that figure is the host-path instrument's `380.9 cold` row, and on the
  glass the same event is the panel's own `first frame 579.545 ms after open` (`docs/15`) / 579.19 ms (`docs/20`), so
  quote the handset number on the handset — because the page already on the glass is drawn by that frame whether or not
  a bake happened, so the only fix for it is a cheaper blur, not a better schedule; and the 398 ms is still spent, on a
  tick nobody is watching, which is what makes it correct rather than free. **While a page moves,
  a frame is a whole page**: an area costing 1.252 ms statically animates at 46.97 ms a tick, and the areas' sums are
  above the page on all three — so do not propose another rect-precision fix; the cost is `fill_rrect_soft` (862.4
  ns/px), `scrim` (634.8) and a photograph `blit` (582.5), against 158.8 for `glass` and 133.8 for an opaque fill.
  The figures are host-path with no framebuffer, so add the 6.47–7.39 ms write and read them as ±15%.
* **Serial 24 is the build on the glass, and `docs/22-serial-24-on-the-glass-what-an-install-has-to-prove.md` is why
  that sentence needs evidence**: the bundle's digests, the `23`-character member-name gate that rejected
  `startim1-serial24.bundle`, the install that printed four successes and then left the dark glass anyway, the
  `setsid env LUCINA_FONT_DIR=… --panel /dev/fb0` line that brought it back, and the two proofs that the running bytes
  are the installed ones — `readlink /proc/<pid>/exe` with no `(deleted)`, plus the `pre-drawn on an idle tick` lines
  only the new code prints (758 ms / 93 ms on a contended boot — **on the handset**: `docs/21` § 21.8's table is a
  handset run, and only §§ 21.1–21.5 use the host-only instrument, so this is a near-doubling of the same call on the
  same class of device). It records the suite as **13 pass / 1 FAIL then 14 pass** on the same binary and says why the
  storm threshold could not be made to mean "the turn was smooth": a `ticks >= 100` window is a wall clock, not a
  gesture, and this handset has no vsync to time against. **That floor did move later the same week, to 60, and the
  reason is in `docs/26` § 26.5** — 100 ticks in 5 s is a 20 fps floor sitting inside a case that also asserts 12 fps.
  And it states the provenance risk in its own words — the tree
  that built this binary carries another lane's uncommitted `lucina-glass` work, so **the merged tree does not
  reproduce the shipped bytes**; compare a future release against § 22.4 knowing that.
* **A browser runs on the handset, and it is not LucinaNet**: `docs/23-the-web-on-the-handset-and-the-116-mib-that-ruled-the-engine-out.md`
  (the engine is 133,599,760 B standing at 63,320 KiB and **peaks at 118,888 kB of RSS to draw one 890-byte local
  file** on a handset with `MemTotal: 155420 kB` and `SwapTotal: 0 kB`. The flash argument against it is weak —
  37,364 KiB free, but 68,644 KiB of what is used is payloads staged in earlier sessions — and the RAM argument is
  strong: **no clean-up buys 116 MiB**, and that build is not a harness build either. So `lucina-net` is the
  arithmetic (512 KiB `MAX_BYTES`, no CSS and no script, one touch area per link per line, no font owned, 33 tests
  driven by a measurer returning eight pixels a letter) and `lucina-app-net` is the screen: **1,790,684 B at
  1,444 KiB resident, 34 ms for a whole page**, after four defects only a real render showed — one of them
  `a && ui.button("Keep") else ui.button("Quit")` drawing both keys, because only the left side of `&&`
  short-circuits. Page 0 of `/dev/fb0` matched the host render at **100.00 % of 153,600 px, worst channel error 0**;
  nobody's eyes were on the LCD, nothing launches the app, there is no keyboard to type an address with, and **no
  NAND partition was written**.)
* **The reader opens pages off the memory card, and the rule that makes that safe runs twice**:
  `docs/24-the-reading-library-on-the-memory-card.md`
* **A rebuild is not an artifact, and a rollback now reads its own source**: `docs/25-what-a-rebuild-is-not-and-a-rollback-that-read-its-own-source.md`
  (Two builds of the very commit serial 19 was cut from: **1,558,740 B** stripped, **3,164,184 B** unstripped against the installed **3,164,196 B** — 12 bytes short, and byte-compared it is **386,047 differing bytes with the first at `0x20`**, inside the ELF header. A profile name is not a toolchain, so **serials 17 and 18 are unrecoverable**; the suite would rather lose two cases than forge a release whose bytes are today's and whose number is yesterday's. The retraction that came with it: `make` *is* deterministic — the rebuilt serial-19 bundle equals the published digest exactly, signature included — so the file called "a re-signed stand-in" **is** the artifact, rebuilt rather than recovered. What the phone then said when asked instead of remembered: `previous/` held serial 24's own bytes while `state` named 23, `staged/23` held the right bytes the entire time, and `status` printed "bytes in apps/previous" as a verified fact it had never computed. Two defects, the second invisible because the first always refused first: `rollback` took its source from a directory and then overwrote that directory with its own backup, so the file it restored from was the file it had just clobbered. Now `source_of()` hashes both candidates, the `.new` sidecars are parked before the backup, `rollback --check` proves a target without writing, and `status` computes its sentence — **58 tests, 55 → 58**, three of them the first that ever ran `rollback` to success. Serial 25 (`3,841,542 B`, `f9d1f84f…`) carries the glass unchanged at `af0fd89a…` and was proven **25 → 24 → 25** on the handset, no NAND written. And the suite's first case is now a relation, not a value: `grep` of the state file for the pinned digest, tested by setting the pin to 64 zeros and watching it FAIL — a guard nobody has seen fail is decoration. **9 cases, 50 steps, 9 pass**.)
  (`fetch::get` is now `fetch::open(url, /* allow_file */ false)` — the boolean is the caller's word that a person chose
  the address; `file_path()` requires a leading `/`, `read_local()` shares the wire's 512 KiB `MAX_BYTES`
  (`crates/lucina-net/src/fetch.rs:18`) so the card is not a way around the cap, and an unknown extension is named and
  refused rather than drawn as markup). **Who may name a local address: the person.** The shelf and a page that is
  itself on the handset may; **a page off the wire may not link to local storage** — typing an address is a choice,
  following a link is not — so the refusal happens in `load()` *before any thread starts* and again inside
  `fetch::open`. No new binary and no daemon were needed: `/init` mounts the card at `/mnt` every boot. To build or
  refresh the library, **re-run `scripts/startim1-library.sh`** rather than editing a page: it converts this repo's
  `docs/` with pandoc (`-f gfm -t html5 --standalone`) into `/mnt/lucina-library/diana/`, writes the index with
  relative hrefs — the case `absolutize` was extended for, and the one a wire page must never get — and re-measures the
  top page off the live handset. It writes no flash and removes nothing. The shelf is
  `/data/lucina/net/shelf.tsv`, `title<TAB>url`, **17 rows**, three of them `file://` and first. Installed:
  **1,796,092 B**, `sha256 e8b2f1fead769a3767d84504eb2ab759cd0d4ee0987e20afa54e315073430071`, mode 755; the suite
  `crates/lucina-apptest/suites/startim1-net.suite` is **6 cases / 47 steps / 6 pass** on the handset, 40 + 12 tests on
  the host. Note for anyone pinning a build: the last edit before it was a clippy `collapsible_if` fix with no
  behaviour in it, and it **changed the digest while the size held** — pin digests, not sizes. The same gate's
  shellcheck step earned its place on this work: `startim1-library.sh` hung each paragraph's argument on its last
  `printf` while the `%s` sat in the first, so the generated index page printed *"read off herself on ."* —
  syntactically perfect, semantically hollow, and `sh -n` cannot see it. Two limits to plan
  against before proposing anything media-shaped: **the running kernel has no audio path** (`/dev/snd` absent,
  `/proc/asound/cards` empty, `/dev/lucina-audio-ctl` absent), so the music player and the voice recorder cannot work
  here at all, and with **8,968 kB free and no swap** the photographs on the card were never attempted; the note
  exports on it are ink fragments, not prose. Nothing a person keeps on that card is named or measured here.)
* **Three keypad nodes, a blinded log, and the audit of the corpus**:
  `docs/26-three-keypad-nodes-a-blinded-log-and-the-floor-that-was-a-coin-toss.md`
  (Serials 26–30, and the four things that were broken in the harness rather than in the panel: `event2`/`event3`/`event6`
  with disjoint masks, and a kernel that drops a code a node does not claim while `write()` returns the byte count;
  `brightness 3 %` logged for a drag to 4 %; an updater that restarted the screen onto `/dev/null`, which made every
  `log` step unfalsifiable while the suite stayed green; a volume case asserting a mixer error that had never occurred,
  because the write **created** the node. Plus the profile A/B that costs 18 % of a frame, `ticks >= 100` flipping on
  one binary four times, `tee: not found` and the runner-side mirror, and the full-corpus audit: 36 charges, 8 that
  survived reading the file, 3 that did not, and the `/proc/loadavg` 8.05-against-11.8 %-of-one-core measurement that
  ended a published explanation in four seconds.)
* **An install can leave the handset with no UI, and `reboot` will not fix it from here.** Serial 23 (`docs/20`
  § 20.5) is the evidence: `lucina-appupdate push --install` replaces the binary and reports `no supervised try left,
  reboot to pick it up`, because `init.sh` gives the panel three tries *per boot* and a long-lived boot may have spent
  them; the install succeeded and the glass stayed dark with no process to wake it. Issuing `reboot` over the wire
  returns cleanly and does nothing — `/proc/uptime` kept counting from the same boot. So after any install, prove the
  panel is running (`/proc/*/exe` links; `pgrep` is absent) and, if it is not, start it with `init.sh`'s own line under
  `setsid`. Do not describe an install as live from the state file alone: the state file records what is on the flash
  of `/data`, not what is on the glass. `restart.rs` has since learned to start the screen itself when the supervisor
  stays silent, **but that change is not on the handset** — the installed updater still prints the sentence above, so
  keep proving the panel through `/proc/*/exe` after every install until a release carries it.
