# startim1 — Olivetti StarTim 1 (Cellon, Qualcomm MSM7627A), reverse-engineering + root + LucinaOS port

Device: **Olivetti StarTim 1** (`ro.product.device=starTIM1`), sold by TIM Italy in 2013, built by Cellon.
SoC Qualcomm MSM7627A (Cortex-A5, ARMv7), 165 MB usable RAM, Android 2.3.6, kernel **2.6.38.6+** (gcc 4.4.3,
built 2013-06-08), NAND page 2048 / OOB 64 / erase 131072, 18 MTD partitions.

This repo is the full record of what was tried, what worked, the tools, the firmware images that could be
recovered, and the vendor kernel. It is written so that an AI agent (or a human) can pick it up cold.

**Status: root achieved; 10 of 18 partitions dumped and re-verified by SHA-256 (the 8 bootloader/modem ones are
unreadable from Linux); LucinaOS ARMv7 Phase 0 has been executed on the handset from RAM — 2026-12-05, it boots with
`fastboot boot` (no NAND write), enumerates as `283b:7627` at High speed and streamed its RAM console to the host
over USB bulk while it was still running: two runs, 5,035 and 5,083 bytes, 0 NULs. And as of 2026-12-05 18:18 the
handset boots **Diana** out of the flash with a root shell on the cable: `boot` and `recovery` were written, on the
owner's instruction, with the image that had just been proved by a RAM boot, and both read back on the device as
`203e1ed74f03fc154b478196df655bf61c1966da334057d779cd80c335986d07`. Nothing else on the NAND was written, and our own
kernel port still has no NAND, panel or MSM UART driver.** As of 2026-12-05 19:36 the handset answers **SSH over
Wi-Fi** as root, and the vendor `msm_fb` under Diana takes an arbitrary picture on the LCD, not just a boot log —
both are RAM-only and neither survives a reboot; see `docs/08-wifi-and-panel.md` for the AR6003 bring-up, the three
ways this vendor `wpa_supplicant` crashes, and the reason a correct framebuffer write can still leave the glass dark.
**And as of the same evening there are two channels, not one: the handset's own vendor `adbd` on the cable now works
under Diana (`uid=2000`, `283b:2055`, push/pull verified), because macOS has no RNDIS host driver and the cable's SSH
is unreachable from that host — `adb` no longer "sees nothing", it sees a second shell.** See `docs/05-lucinaos.md`
and, for the device-mode USB result and the write-back bug that hid it, `docs/07-usb-bring-up.md`; for the adb +
Wi-Fi results, the four bugs the live boot logic had, `docs/09-adb-and-the-two-channels.md`; and for the update that
went onto the flash, why a Linux-side `nandwrite` cannot work on this kernel, and how LK hands out fastboot by
itself when a boot partition is unreadable, `docs/10-the-flash-write-is-a-bootloader-job.md`.

**As of 2026-12-05 22:20 `boot` holds the newer build** — sha256
`4b124075f5e76c9ccc22b4b82992a7f0b74e7b745afae5dc98476afc654a34b4`, read back off the partition byte-identical, and
`/init` brings up the WLAN and `adbd` **by itself on a cold boot**, at 12.28 s and 12.99 s (`docs/10-the-flash-write-is-a-bootloader-job.md`
§ 10.7). `recovery` still holds the `203e1ed7…` build, deliberately, so there is a fallback that differs from the image
under test. Getting the new build in produced this repo's main hardware finding: **a NAND partition cannot be written
from Linux on this handset.** BusyBox `nandwrite` exits 0 and leaves every page `EBADMSG`; this `mtdchar` implements
no `MEMREADOOB`/`MEMWRITEOOB`, so the parity is neither inspectable nor repairable from userspace. Writes go through
LK fastboot — and LK offers fastboot by itself when the partition it tries to boot is unreadable (§ 10.5), so a bad
flash is recoverable without hands.

**As of 2026-12-06 04:35 the handset is running as a phone, not as a shell.** `userdata` (`mtd12`) is UBIFS mounted
at `/data` — the one thing that survives a reboot, since the ARMv7 musl root is a ~13 MB ramdisk the kernel unpacks
afresh every boot — and Diana's own UI runs on `/dev/fb0` out of it: 320x480 px = 480x720 dp at 0.667 px/dp (360x540
dp at 0.889 px/dp since serial 14, `docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md`), first frame 1454.8 ms
after open, **6.5 fps raised to 25.8–29.7 fps** by a retained canvas with dirty-area tracking and by
making the 33 ms tick a deadline (`docs/14-from-6-5-to-29-7-frames-per-second.md`; there is no vsync on this panel, so
the loop's own tick is the frame clock — and **every `fps` in `docs/14`–`docs/18` is loop ticks a second, not pictures
a second**, because the panel's `frames` counter rises on a tick that drew nothing; `docs/19` § 19.4 found that and
`docs/20` § 20.2 retracts the headline. The instrument that does separate them is the report's own `drew`/`ticks` pair,
and the release on this phone reports 30.2 fps with nothing to draw and 22.9 fps through a turn that repaints 99.6 % of
the page every tick). The touch path is proven on hardware from the receiving end of the socket,
and an app update is installed **by a tap on the glass**: `panel: touch down at 240,642 dp, card took it` →
`installed serial 13 version 2026.12.06-13`, with the bytes it replaced kept in `/data/lucina/apps/previous`. Five
installs ran, three by tap and two over SSH, and **the updater never writes flash** — it opens no MTD device and
refuses any bundle member of `Kind::Partition` before a byte is written
(`docs/13-an-app-update-system-that-never-writes-flash.md`). `docs/11-data-the-only-thing-that-survives.md` and
`docs/12-diana-on-the-glass.md` carry the boot, the digitiser, and the six evdev rules the touch work produced.

**As of 2026-12-06 10:30 the phone is drawn at its own size, and the glass goes dark by itself.** The panel's first
line is now `panel: msmfb30_80301 320x480 at 16 bpp -> canvas 320x480 px = 360x540 dp at 0.889 px/dp`: `DESIGN_W` was
480.0 — a *large* window class, on a phone — and is 360.0, with fewer elements per screen, so every element is a third
bigger in the hand with no widget changed. Idleness is decided by the existing proved `lucina-standby` state machine
through a new seam, `crates/lucina-app-glass/src/screen.rs`, which writes `/sys/class/graphics/fb0/blank` (`4` = lcd
off, `0` = lcd on; **not** `FBIOBLANK`, because opening and the last close of `/dev/fb0` are themselves lcd events on
this driver) after `--screen-off <minutes>`, default 1. At rest the panel draws and writes nothing: **0/2400 idle
frames became 1754/1800**, 28.80 ms → 1.22 ms of drawing a frame, 8.1 → 29.1 fps lit. And the mechanism
`docs/14-from-6-5-to-29-7-frames-per-second.md` § 14.2 assumed made partial writes safe does not exist here:
**`FBIOPAN_DISPLAY` returns `EINVAL`** even though the driver reports three pages of 480 lines and `ypanstep 1`. Both
changes shipped as serials 14 and 15 through the same updater — into `/data`, no partition written.
`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md`.

**As of 2026-12-06 11:20 standby puts the light out too.** The owner's report — "when standby bakllight is not off but
screen is dark" — was correct, and what this repo said about the backlight was not: `blank` runs
`mipi_hx8357_lcd_off`, whose text (disassembled out of live kernel memory) never calls
`mipi_hx8357_set_backlight`, and `/sys/kernel/debug/gpio` shows **`gpio-96 (lcdc_bl_en)` still `out hi`** through a
blank. The lamp is therefore real and lives on `/sys/class/leds/lcd-backlight/brightness` (`max_brightness` 255) as an
*leds* device — `/sys/class/backlight` exists but is empty, which is what the old "there is no backlight" was
mistaking for absence. `Glass` (`crates/lucina-app-glass/src/screen.rs`) now owns both nodes, writing the lamp after
the blank in each direction, one write per transition: serial 15 held the pin high for 104 s of dark, serial 16 drops
it at the moment dmesg shows `lcd_off` and feeds it again on a tap. Shipped as **serial 16** (`2026.12.06-16`) through
the same updater, into `/data`, no partition written, and the three preview renders are byte-identical to serial 15's —
which is the proof that a standby change touched no pixels. `docs/16-the-standby-light-that-stayed-on.md`.

**As of 2026-12-06 11:45 the glass has a brightness, and the settings exist.** "fix the setting i also want to be able
to fix the brightness" turned out to be two things. The saved idle-minutes setting had never worked on a handset — not
because the panel ignored it, but because **nothing in the boot creates `/data/lucina/settings`**, so
`echo 2 > /data/lucina/settings/screen-off` failed with "No such file or directory"; the panel now writes the two files
it is running if they are missing, never over a number that is already there. And `brightness` is now a setting: a
percent of the node's own `max_brightness` (read, not assumed), 1..100, re-read once a second so ssh can dim the phone
without a restart, with standby still owning 0 and the wake returning the *setting* rather than 255. Verified on the
handset: `echo 40` → `node=102 pin=hi` inside a second, dark at 42 s → `node=0 pin=lo`, a tap → `node=102`. Shipped as
**serial 17** (`2026.12.06-17`), into `/data`, no partition written, and the three preview renders are byte-identical to
serials 14–16. `docs/17-the-setting-nobody-could-write.md`.

**As of 2026-12-06 13:00 the lag was benchmarked, and the average turned out to be the instrument's bug.** "also
animations are laging benchmark them" could not be answered by a report that printed one `ms of drawing per frame` —
an average conceals a tail. `Stats` gained a seven-bucket frame-cost histogram (`FRAME_BUCKETS = [8, 16, 25, 33, 50,
100]` ms), `ms_worst` and `over`, sampling only frames that actually drew and never `--verify` ones, and the panel was
timed under three passes: 15 s untouched, 380 `touchmove`s with no page turn, 5 full-width swipes. Three causes, in
that order — blend tables rebuilt for every row of every plate (768 float operations to lay down a run of at most 89
px; 22.4 → 2.7 ns/px, bit-identical), dirtiness following the finger across the whole page (a 40 px move repainted the
74,560 px header, 48.5 % of the page), and a frame costing the **passes it makes over its pixels** rather than a count of them (serial 18 cut 23 % of a drag's
pixels and 67 % of its drawing time — 111,967 → 86,676 px against 56.07 → 18.66 ms — which no per-pixel price accounts
for; the "a quarter of the pixels for a tenth of the time" figures first printed here came from a run whose report is no
longer kept, and `docs/18` § 18.5 now carries the surviving session. Serial 19 made `clear()` and the backdrop copy
clip-aware and passed `rows()` as the slice it already is, and with the pixels held still — 86,676 → 85,951 — the
average did not move while the tail and the write did: 147 of 412 late became 54 of 411, 5.56 ms of writing became
3.75). One panel at a time on the same warm handset (the practice, and now a case in the suite — the serial 17/18/19 reports
themselves are not on this host, which `docs/18` § 18.7 says in the section that prints them): a drag goes
**13.0 → 27.5 → 27.4 fps** and its deadline misses **147 → 54**, and a turn runs at 22.3 fps while drawing *more* of
the page per frame than serial 17 drew at 13.3 — the visible gain is in the tail, not the mean. **The first run of the
benchmark was thrown away and is published as a correction**: a `kill` typed outside the `ssh '…'` quotes left the
handset's own supervisor and panel running beside the binary under test. Shipped as serials **18** and **19**
(`2026.12.06-18`, `2026.12.06-19`) through the same updater, into `/data`, no partition written, with the three preview
renders byte-identical to serials 14–17 — no pixel moved, only what it costs. `docs/18-the-average-was-the-bug.md`.

**As of 2026-12-06 14:20 there is a test suite, and it runs on the handset rather than on the build host.**
`lucina-apptest` is a seventeen-verb suite language (the count `explain` prints), an interpreter that ships as a static
armv7 binary (966,176 B at `26f7ff1c…`, the image installed on the handset on 2026-12-09: `docs/19` § 19.8), and eight
suite files in the tree
(`startim1-boot`, `startim1-glass`, `startim1-appupdate`, `startim1-net`, `startim1-radio`, `startim1-timesync`,
`startim1-tailnet`, `TEMPLATE`). A suite cannot name a flash
write, `write` reaches settings only, a step is `execve` and never a shell, and every copy is hashed on the far side
before it is renamed. The report carries its measurements — one line per step, an absolute per-case deadline, a step
that fails never stopping the case, `known-fail` as a parking lot that prints `FIXED` the day the bug stops existing.
On the phone, re-measured on 2026-12-08 against the installed release: **boot 8 cases / 30 steps — 7 pass, 1
known-fail**; **appupdate 9 cases / 70 steps in 5 s — 9 pass, no known-fail**; **glass 19 cases / 139 steps in 292 s —
19 pass**; **TEMPLATE 10 cases / 37 steps in 7 s — 8 pass, 1 known-fail, 1 skip** — the rollback case that had been
parked closed in serial 25, and the suite now opens with a case that
fails if the pins stop describing the handset (`docs/25-what-a-rebuild-is-not-and-a-rollback-that-read-its-own-source.md`);
and it failed three times in its own favour — the `touch` step passing whatever the injector returned,
two pushes colliding on one scratch filename and reporting a corrupt copy, and the panel's own `frames in …` block
arriving about once per 2100 drawn frames, which meant 16, 60, 250 and 400 injected page turns produced no number to
read inside a watched case (the two numeric `panel` cases were parked for that reason; making the report a window on a
clock un-parked them, and they are green now). The guard against a release that only *looks* installed fired on its
own: the appupdate suite went from 9 pass to **3 pass, 6 FAIL** the moment the handset moved to a serial the pins did
not name. A `run` can also keep its own transcript on the handset with `--report`, because the hardened push used the
handset's `tee` and this busybox image carries the applet but has no `/bin/tee` — a suite copied and hashed in full
reported zero lines.
`docs/19-a-test-suite-that-runs-on-the-phone.md`.

**As of 2026-12-06 15:45 the buttons go dark with the glass, and a page turn is composed out of copies.** The owner's
two complaints — "it still lags, and the button backlight is still on with the screen off" — became serials 20, 21 and
22. The keypad lamp is a **second PMIC channel**: `lcd-backlight` and `keyboard-backlight` are separate, standby had
been writing only the first, and `crates/lucina-app-glass/src/screen.rs` now owns both — proved on the glass by one
suite case, `255`/`255` awake and `0`/`0` ninety seconds later. The panel's self-report became a **window on a clock**
(5 s lit, 60 s dark) and gained `ticks`, `dark` and `drew`, which is the instrument `docs/19` lacked: `frames` is a
loop-tick count, so **every `fps` published in `docs/14`–`docs/18` is ticks a second and not pictures a second**, and
only `drew` can say nothing was painted without also saying the panel hung. A turn had been composed with `blit` —
500–690 ns per destination pixel, an SDF corner test and a bilinear resample for two full 153,600 px pages every
frame — and is now composed with `paste`, row copies that honour the clip: **4.1–4.6 fps and 200.36–236.22 ms of
drawing a frame became 18.4–22.2 fps and 36.24/37.96/44.39 ms**, worst frame 528.8 ms became 110.8–165.7, the write
held at 6.27–7.39 ms, at the cost of four decorations — the leaving page's zoom-out, its drift, the shadow ahead of
the edge, its rounding. Those four are what was given up; the **155 ms** this passage used to charge them is the price
of the *mechanism*, and `docs/20` § 20.2 derives it that way — `blit` at 500–690 ns/px across two whole 153,600 px
pages, with no `rad = 0` fast path, so a flat slide drawn with `blit` costs the same milliseconds. Nothing in the
record separates the decorations' own share from the two full-page blits that carried them. What is left of a turn is ~46 ms of
which ~39 ms is rasterizing the arriving page, and `--panel-parts` on the handset says why: settled areas pay
shadow-and-blit prices (`stack` 32.04 ms at 747.2 ns/px, the 0.7%-of-a-page `clock` at 1,395 ns/px), which is
`lucina-glass` work and is named rather than done. Running the rewritten suite caught four defects in the tool — a
`panel` step reading a window closed before the case began, thresholds written against `frames`, a "settled page"
measured while it was still settling, and `--case` refused by a filename guard — leaving the glass suite at **11 pass,
1 fail of 12 cases, 77 steps in 171 s**, with the failing case passing alone. Serial 22 went in over the wire, no flash
write, the previous binary kept: 3,177,172 B `sha256:da7d7619d69455781fa85d03a75707a76ce8cb02551b698b45b4eadb8f80428c`,
bundle `sha256:de0d21c7c8ff9a9082429e28fa3efd3b41e4d7f7e8d26519a23bde0b480ddc90`, and the three `--preview` digests
unchanged from serial 21 — the proof that a slide rewritten from resampling to copying changed no settled pixel. One
correction, kept because it changes what to fix next: `/proc/cpuinfo` reports `CPU part : 0xc05` with `vfp edsp
thumbee neon vfpv3`, so this Cortex-A5 **has** a floating-point unit — which is what `docs/18` § 18.3 already says, and
the "no FPU" explanation it replaced is in the private bring-up record, not in these pages. Either way the
22.4 → 2.7 ns/px measurement stands and the core's name is not the reason.
`docs/20-the-second-lamp-and-the-turn-made-of-copies.md`.

**As of 2026-12-06 16:20 the handset runs serial 23, and the interesting part is how it got there.** The change was
one log sentence — `screen-off` holding `0` is the *never* value, and it was being printed as `dark after 0 s idle`
next to a `status()` that says `never dark` for the same number. The install then exposed the update system's real
failure mode: `lucina-appupdate push --install` replaced the binary and reported `no supervised try left, reboot to
pick it up`, because `/init` gives the panel three tries *per boot* and this boot had spent them, so a successful
install left a dark glass and no UI process; and `reboot` over the wire returns cleanly without rebooting
(`/proc/uptime` read `58610.85` s afterwards). Recovery is `init.sh`'s own line under `setsid`, which is what the panel
is running under now — 3,177,064 B `sha256:36bc31970880fd2d1d8fe4a8c199205ae19f37885c6c5ec850f6b2247608e727`, first
frame 579.19 ms after open, 26.8 fps with 45 of 134 ticks drawing. Running the suite a second time also caught its
fifth defect: *a touch reaches the glass* asserted a wake without ever darkening the glass, so it passed on an idle
phone and failed on a used one. It puts the glass down first now, and a state file is no longer treated as proof that
anything is on the screen. Against this binary the glass suite ran `12 cases, 84 steps in 254 s -- 12 pass` — twelve
cases, none skipped, the first fully green run — and `docs/20` § 20.4 prints the three report windows it measured.

**As of 2026-12-06 17:00 every animated element has a number of its own.** The owner asked which of them were
fluid and which still needed work, and neither a page's 36–44 ms nor a storm's 18.4–22.2 fps could answer that, so
`lucina-app-glass --panel-anims` runs twelve elements through the panel's own `Composer::frame`, each fired by its
real gesture — a core action word, a press/release, or a drag injected as the `Pointer` events the page actually
reads — and fails loudly if an element has stopped answering its gesture. The split is clean: the build page's
three elements nearly fit (26.28–32.74 ms against a 33 ms tick) and every agenda and notification element misses
outright (39.07–52.16 ms, 9–13 effective fps), while at rest *nothing* repaints — 16/16 idle tails per element and
0 px of never-resting areas, matching the live log's `597 ticks with the glass dark, 0 of the 6 frames drew`.
Two causes, both new. A page turn opens with **385–408 ms** because `Backdrop::ensure` blurs the arriving page's
photograph inside that frame — the blur itself is 259.384 ms, 1688.7 ns/px, 6.7× rasterizing a whole page — and the
run that turns to the page with `backdrop: None` opens at 56 ms, with the wake 380.9 ms cold against 28.29 ms warm
as the second witness. And while a page is in motion the clipped rects buy nothing: an area that costs 1.252 ms
statically animates at 46.97 ms a tick, and the areas' own sums exceed the whole page on all three pages. What
costs a frame is **soft edges over photographs** — `fill_rrect_soft` 862.4 ns/px, `scrim` 634.8, a photo `blit`
582.5, against 158.8 for the `glass` composite they serve. `docs/21-an-inventory-of-motion-and-the-400-ms-first-tick.md`.

**As of 2026-12-06 18:50 the owner said *fix*, and item 1 of that list is done.** The 385–408 ms belonged to
`Backdrop::ensure` blurring the arriving page's photograph inside the first tick of the turn, and the panel — not the
glass — decides when a canvas first asks, so the bake moved to a tick that drew nothing: one page per still tick, into
a scratch canvas that never reaches the display, and the canvas returned once every page has its field. Measured on the
handset, twice per turn by `--panel-anims`: a turn into agenda opens at **46–48 ms instead of 381–392**, its worst tick
falls from 381–399 ms to 68–88 ms and its mean from ~65 to ~46 ms, and the move's wall clock drops about 30%. The
control is the turn into the page with `backdrop: None`, which moves from 55 to 45 ms — inside the instrument's ±15%,
i.e. not at all, exactly as the attribution predicted. The live loop was proved the same way without installing
anything: run for eight seconds, it logged `agenda pre-drawn on an idle tick in 398 ms` and then reported *91 frames of
which 0 drew at 0.00 ms*, so the bake is one-shot and a settled page still repaints nothing. What survives: the cold
wake and a process's very first frame stay ~380 ms on the host-path instrument (§ 21.2's `380.9 cold` row — on the
glass the same event is the panel's own `first frame 579.545 ms after open`, `docs/15` § 15.6, so quote the two apart);
that frame draws the page on the glass either way, so only a cheaper blur fixes it. And a turn is still a whole page
per tick — the spike is gone, the ~21 fps is not. Nothing was
installed and no partition was written; § 21.8 has the table, the trade and the remaining fix order.

---

## TL;DR for an agent

1. Read `AGENTS.md`, then `docs/03-root-diary.md` (every route, with evidence) and `docs/04-dump.md`.
2. The only working root is **CVE-2012-4220** through `/dev/diag` (world-writable, `0666`):
   `DIAG_IOCTL_GET_DELAYED_RSP_ID` (ioctl 8) writes a 16-bit counter to an **arbitrary kernel address**.
   Source: `tools/diagexp2.c`. It overwrites `modprobe_path` (address `0xc0745ca4`, from the kernel symbol
   table) with a shell script, then triggers `request_module()` by exec'ing a file with an unknown binary
   format. The script runs as **uid 0**.
3. The counter is monotonic and **saturates at 0xffff**; it resets on reboot. Write all needed halfwords in
   **ascending value order**, all in one boot. Never loop past 0xffff.
4. To dump partitions, put `tools/dump.rs` in the root script (see `docs/04-dump.md`).
5. To boot LucinaOS: `scripts/pack-startim1.sh` builds a page-2048 Android boot image; `fastboot boot` it
   (RAM only — this LK answers `Booting OKAY`, so a Phase-0 cycle writes nothing and takes about a minute). The
   kernel's log comes back two ways: live over USB bulk from `283b:7627`, and afterwards out of
   `/proc/last_kmsg`. See `docs/05-lucinaos.md` and `docs/07-usb-bring-up.md`.
6. **Never flash anything.** The phone has no public firmware; `recovery` is the only partition this project
   may ever write, and only with an explicit owner go-ahead. Never issue `fastboot getvar` at this handset: it
   resets the USB stack and can brick the phone. A Phase-0 run now asks the modem for a warm reset and comes back
   on its own — into **Diana**, not Android, since `boot` holds our image. If it instead parks, hold Power.
7. There are **two** root-ish shells today: `ssh root@<rndis-ip>` over the cable (uid 0) and, when the gadget has
   the adb function enabled, `adb shell` on the same cable (uid 2000) — the second one exists because **macOS has no
   RNDIS driver and cannot reach the handset any other way** (`docs/09-adb-and-the-two-channels.md`). Wi-Fi comes up
   **by itself from `/init` on the flashed image** (`docs/10-the-flash-write-is-a-bootloader-job.md` § 10.7,
   associated at 12.28 s); `SSID=... PSK=... ./scripts/startim1-wifi.sh` is the re-run for a boot where a block
   failed, and the address changes every boot (`docs/08-wifi-and-panel.md`). To put anything on the LCD, keep an fd on
   `/dev/fb0` open or `msm_fb` blanks the panel when your writer exits — the panel app holds one for you.
8. The only thing that survives a reboot is **`/data`** (UBIFS on `userdata`, `docs/11-data-the-only-thing-that-survives.md`);
   the rootfs is a ramdisk. Apps are updated with `lucina-appupdate`, **which never writes flash** and refuses any
   bundle carrying a partition member (`docs/13-an-app-update-system-that-never-writes-flash.md`). Touch is injected
   with `lucina-sendkeys --echo`, because a write to `/dev/input/event1` returning success proves nothing
   (`docs/12-diana-on-the-glass.md` § 12.5).
9. The panel is a **360 dp phone** (`320x480 px = 360x540 dp at 0.889 px/dp`) and it darkens the glass itself by
   writing `/sys/class/graphics/fb0/blank` — `4` off, `0` on, `--screen-off <minutes>`, default 1. Do not use
   `FBIOBLANK` (open and last close of `/dev/fb0` are themselves lcd events) and do not plan around page flipping:
   `FBIOPAN_DISPLAY` returns `EINVAL` on this kernel (`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md`
   §§ 15.1, 15.5).

---

## What worked

### Root (persistent per boot, reproducible)

`/dev/diag` is `crw-rw-rw-`. The diag driver's `DIAG_IOCTL_GET_DELAYED_RSP_ID`:

```c
struct diagpkt_delay_params { void *rsp_ptr; int size; int *num_bytes_ptr; };
ioctl(fd, 8, &params);   // *(u16*)rsp_ptr = delayed_rsp_id++;  *(int*)num_bytes_ptr = 2;
```

There is no `access_ok()` on `rsp_ptr` — pass a **kernel address** and the driver writes 2 bytes of the
current counter there (little-endian halfword). Each call increments the counter by one.

The exploit writes the string `/data/local/tmp/r` over `modprobe_path` (`0xc0745ca4`, symbol `D modprobe_path`
from `/proc/kallsyms`, see `kernel/kallsyms.txt`), then exec's `/data/local/tmp/trig` whose first four bytes
are `ff ff ff ff`: no `binfmt` matches, the kernel calls `request_module("binfmt-ffff")`, which runs
`modprobe_path` as root. The script `/data/local/tmp/r` is the payload.

Verified on the device: `uid=0(root) gid=0(root)` (see `docs/03-root-diary.md`).

### Firmware recovered

| Partition | Size | Where |
|---|---|---|
| boot | 5,505,024 | `firmware/boot.bin` (kernel 0x35f3a4 @0x208000, ramdisk 0x275aa @0x1300000) |
| recovery | 7,340,032 | `firmware/recovery.bin` (kernel 0x35f3a4, ramdisk 0x63357) |
| system, userdata, cache, flex, splash, misc, kpanic, FOTA | — | dumped to the SD card, hashes in `firmware/MANIFEST.txt`; not committed (size/privacy, see `docs/04-dump.md`) |

The vendor kernel was extracted from `boot.bin`: `firmware/zImage` (3,535,780 B), decompressed to
`firmware/Image.raw` (7,844,076 B, raw ARM Image, load address **0xC0008000**), ramdisk
`firmware/ramdisk.cpio.gz`. `/proc/kallsyms` is in `kernel/kallsyms.txt`; `sys_setresuid` at `0xc00b4258`
maps to `Image.raw` offset `0xac258` — the mapping is verified.

### LucinaOS Phase 0 on the hardware

**Observed running, 2026-12-05.** `fastboot boot <bootimg>` → LK replies `Sending 'boot.img' (70 KB) OKAY
[0.019s]` / `Booting OKAY [0.004s]` and jumps to the kernel with `r0=0, r1=machtype 3351, r2=ATAG list`; the image
executes out of DRAM and **nothing is written to NAND**. The kernel's own first log lines are the proof it ran on
this silicon and not in QEMU:

```
LUCINA-STARTIM1-PHASE0-BEGIN
midr 0x410fc051 impl 0x41 arch 0xf part 0xc05 variant 0x0 rev 0x1
dram 0x00200000 load 0x00208000 tags 0x00200100
board Startim1
```

It then drives the USB device controller at `0xa0800000` itself, enumerates as `283b:7627` at **High speed**, reaches
`Phase::Configured`, and streams that console to the host over bulk IN — 5,035 and 5,083 bytes in two runs, byte-exact
against the same boot's `/proc/last_kmsg`, 0 NULs. The run ends with `PCOM_RESET_CHIP` and Android comes back on its
own. Full stage table, the write-back bug that made the first stream 87% empty, and what is still open:
`docs/07-usb-bring-up.md`. That kernel is still shell-less: it has no NAND driver, no panel driver and no MSM UART.
The shell this handset gives today comes from Diana — the vendor kernel with our initramfs — over RNDIS, from the
flash (`docs/05-lucinaos.md`), not from anything on this page.

The stock `boot.bin` (5.5 MB) is **rejected** by this LK with `incomplete bootimage` — small images boot fine; see
`docs/05-lucinaos.md`.

Diana on this handset is three things, inventoried with sizes, test counts and what each has actually done in
`docs/05-lucinaos.md` § *The Rust pieces*: the **ARMv7 kernel** (`kernel/armv7` — a 336-line assembly boot head
plus `mm`/`trap`/`ramcons`/`pcomm`/`hsusb`; the i.MX6 drivers and GIC/serial/timer are never entered on this board),
the **boot-image tooling** that substitutes for a bootloader config (`crates/lucina-bootimg` +
`scripts/pack-startim1.sh`, which tests its own size gate), and **minimal Diana userspace** (`userspace/crates/
lucina-init`, 113 host tests, `Board::Startim1` named only from the command line and starting an empty child list
— no NAND driver, no panel driver, no MSM UART yet). The userspace is not in the image: the packer emits a
zero-byte ramdisk until Phase 1.

What answers on the handset's USB bus today is **Diana, from the flash** — the shell is `uid=0(root)` on
`<rndis-ip>`, and `adb` answers on the same cable as `uid=2000` once the gadget carries the adb function (it is
the vendor `adbd`, in the image built that evening; `docs/09-adb-and-the-two-channels.md`). The bare-metal Phase-0
kernel is what the USB console work runs, and it runs
from DRAM (`fastboot boot`), which is how it is tested without spending a write. The image that carries the shell —
`out/diana-startim1/lucina-diana.img`, 5,089,280 B, the stock vendor zImage with our 1,549,569-byte initramfs — is
in `recovery` **and** `boot` since 18:18 on 2026-12-05, verified by hashing the partitions from inside the running
system rather than by trusting `fastboot`'s `OKAY`; `docs/05-lucinaos.md` § *Why not just flash `recovery`?* is the
reasoning, including what the write settled about LK's signature checks.

### The LCD and the Wi-Fi (RAM-only, both)

Diana boots the **vendor** kernel, so the vendor drivers come with it, and two of them are now known well enough to
use. The panel is `msmfb30_80301` on `/dev/fb0`: 320x480, 16 bpp, `stride` 640, three pages of 307,200 bytes,
RGB565 little-endian (proved by decoding a read-back into legible text). The catch is that `msm_fb` runs
`mipi_hx8357_lcd_off` when the **last** opener closes the device: the pixels survive, the glass goes dark, and
neither `blank` nor `state` nor the backlight attribute says so — that silence is about the panel, not a licence to
ignore the lamp, since `docs/16-the-standby-light-that-stayed-on.md` § 16.3 finds the backlight pin still `out hi`
through such a dark. Hold an fd open and the picture stays up — `boot-logs/lucina-lcd.png` is rendered from such a
read-back.

The radio is an **AR6003 on `mmc1`** that does not enumerate until the vendor driver is loaded
(`librasdioif.ko`, then `ar6000.ko ifname=wlan0 fwpath=/system/wifi/ath6k/`); the card appears as a side effect of
the `insmod`. With that, plus a supplicant config that avoids the three things which crash this `wpa_supplicant`
build, plus a static address (dhcpcd is broken) and `iwconfig wlan0 power off` (132 ms → 2.3 ms round trip), the
handset answers `ssh root@<wlan>` as uid 0. `scripts/startim1-wifi.sh`, and `docs/08-wifi-and-panel.md` for the
measurements and the dead ends.

### Two channels on the cable and in the air (2026-12-05, evening)

Run from the live shell that same evening, and now written into the image's `/init`: the handset's **own vendor
`adbd`** (138,388 B, ELF32 ARM EABI5 static, sha256 `15d99b757dbcf66f…`, taken from the vendor boot ramdisk) starts
under Diana, the gadget goes `283b:2054 → 283b:2055`, and the host sees three interfaces — RNDIS control
(`224/1/3`), CDC data (`10/0/0`) and `starTIM1 ADB Interface` (`255/66/1`). `adb shell` gives uid **2000** on
`lucinaos` / 2.6.38.6+, and `adb push` / `pull` round-trips a 38-byte file with matching sha256, which
`lucina-sshd` cannot do (no sftp, no scp subsystem). The reason to bother at all: **macOS has no RNDIS host driver**,
so on that host the adb link is the only cable shell there is. Wi-Fi, in parallel, came up from the boot logic
itself — `ssh` as uid 0 over `wlan0`, 4/4 pings at avg **2.303 ms**.

Four bugs fell out of running it rather than reading it, each with its measurement in
`docs/09-adb-and-the-two-channels.md`: a `/proc/mtd` parser that fed a partition's **size** to `mknod` and took the
character major (90) instead of `mtdblock` (31); an ash `$(( ))` which is a **fatal syntax error** and not a failed
substitution, which is why a Wi-Fi failure looked like silence; the vendor `wpa_supplicant` **segfaulting on a
root-owned config** because it drops to uid 1010 before opening the file a second time (`0600` root → `rc 139`;
`0600` owned by 1010 → associates within 20 s); and `adbd` making the same move to uid 2000 — so the fix for a
running `adbd` that answers nothing is `chown 2000` on the gadget nodes, under the rule that an **open
`/dev/android_adb` fd proves the link and a live process proves nothing**.

### The handset as a phone: `/data`, the glass, the tap, the frame rate (2026-12-05 → 2026-12-06)

Three things the earlier sections could only plan are now measured on the running handset. **Storage that survives**
— `userdata` as UBIFS at `/data`, holding the apps, the fonts, the node key, the panel log and the update state, with
a marker re-hashed byte-identically across three cold boots (`docs/11-data-the-only-thing-that-survives.md`; getting
it mounted cost three flashes and one character, a space where `/proc/mtd` has a colon). **A UI that is Diana's own**
— `lucina-app-glass --panel` painting the phone layout on `/dev/fb0` at 480 x 720 dp (360 x 540 dp since serial 14,
`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md`), and the host and the armv7
build rendering byte-identical PNGs, so what was reviewed on a laptop is what the glass gets
(`docs/12-diana-on-the-glass.md`, whose six evdev rules are the part worth reading). **An update path a person can
tap** — `crates/lucina-appupdate`, signed records on the project's existing key (`1917f5ee6197c1fd`), bundles pushed
over SSH and installed either by the tap or by us, `apps/previous/` as the rollback because there is no A/B slot, and
`Kind::Partition` refused by every verb (`docs/13-an-app-update-system-that-never-writes-flash.md`). The screen went
from 6.5 fps to 25.8–29.7 in the same sitting, for the two reasons in
`docs/14-from-6-5-to-29-7-frames-per-second.md`: a whole page was being rasterised, and the loop slept 33 ms *after*
the work instead of inside it.

The same screen the next morning: **360 dp with fewer elements, an idle glass that blanks itself through
`/sys/class/graphics/fb0/blank`, 1754/1800 frames that draw and write nothing, and no page flipping — the ioctl does
not work here** (`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md`).

## What does NOT work (do not retry)

* **zergRush** (CVE-2011-3874): the vendor libsysutils has the fix; vold never crashes.
* **KingRoot leftovers** (`ku.sud`, `sutemp`, setuid root, `/system/xbin/su`): they need the
  `com.kingroot.kinguser` app for their UI socket; it is not installed, every call times out.
* **`/proc/pid/mem`** (CVE-2012-0056): writes return `EINVAL` even for `/proc/self/mem` — mem_write is disabled.
* **Recovery update.zip**: the stock recovery verifies whole-file signatures and rejects our AOSP-testkey
  package. Both the modern PKCS#7 footer and the correct 2.3 raw-RSA footer (256-byte signature + 6-byte
  footer, `sig_start/ff ff/comment_size`) were tried; both rejected. `tools/sign23.py` is the correct
  signer — the key is simply not trusted.
* **EDL / Sahara**: never enumerates; `fastboot oem edl` unknown; the `283b:2053` diag endpoint is read-dead.
* **`dhcpcd` on the handset** (vendor 4.0.15): exits immediately, prints nothing, takes no lease, even with a
  writable `/data/misc/dhcp`. Give `wlan0` a static address instead — `docs/08-wifi-and-panel.md`.
* **Changing the Wi-Fi MAC** (vendor AR6003 driver): `ifconfig wlan0 hw ether ...` is refused with
  `SIOCSIFHWADDR: Not supported`, and the driver randomises the address at every boot because `/data/misc/wifi/softmac`
  is unreadable on a read-only `/data`. Expect a new address per boot.
* **`iwpriv` on this driver**: none of the private ioctls its strings advertise are registered
  (`wlan0: no private ioctls`). Read state from `iwconfig` and `dmesg`.
* **The cable shell from a Mac**: macOS has **no RNDIS host driver** — the handset appears as `283b:2054` and no
  interface is created, so `<rndis-ip>` does not exist there. Use `adb` on the same cable, which is userspace
  libusb (`docs/09-adb-and-the-two-channels.md`).
* **A software route into fastboot from a healthy `boot`**: every `adb reboot bootloader` recipe here went through
  Android's init, which no longer runs. `/proc/sys/kernel/restart_cmd` is absent, `kexec` has zero hits in
  `firmware/Image.raw`, and there is no `PCOM_RESET` path to boot-loader mode — so from a working system, LK takes a
  hand on the device: **Power + Volume Down** (`docs/09-adb-and-the-two-channels.md` § 9.7). One exception, measured:
  if the partition LK tries to boot is *unreadable*, it enters fastboot on its own, and `reboot -f` gets you there by
  software (`docs/10-the-flash-write-is-a-bootloader-job.md` § 10.5).
* **Writing a NAND partition from Linux**: BusyBox `nandwrite -p /dev/mtd10` exits 0 and leaves every page
  uncorrectable (`EBADMSG`, `docs/10-the-flash-write-is-a-bootloader-job.md` § 10.2). This kernel has no
  `MEMREADOOB`/`MEMWRITEOOB` at all, so the parity cannot be inspected or repaired from userspace (§ 10.4). Writes go
  through LK fastboot.
* **Injecting a tap the obvious way into the digitiser**: `event1` (`ms-msg20xx`) advertises `EV=9` — `EV_SYN` and
  `EV_ABS` only — so an injected `BTN_TOUCH` is accepted by the kernel and dropped, and a lift sent as a bare
  `SYN_REPORT` reaches no client at all. A synthetic finger-up is `ABS_MT_TRACKING_ID = -1`, and `evdev_write`'s
  success means only that the fd was open: measure with a reader (`lucina-sendkeys --echo`),
  `docs/12-diana-on-the-glass.md` § 12.5.
* **Reading evdev records at 24 bytes here**: `struct input_event` is **16** on this 2.6.38/armv7 build (32-bit
  `timeval`) and 24 in a host build. The wrong stride does not fail, it reads a stream of garbage at a drifting
  offset — a screen that ignores you, `docs/12-diana-on-the-glass.md` § 12.4.
* **Sending dp to the injector**: `lucina-sendkeys touch:X,Y` takes **device pixels**. Passing dp is not an error, it
  is a contact clamped to the far edge (`240,642` dp lands at the ceiling `480,720` dp); the update card's centre is
  `160,428` in the units the tool wants (§ 12.7).
* **The GPU as a way to a faster screen**: no 2D engine on the a2xx generation, `/dev/kgsl-3d0` opens and `read()`
  blocks, and there is no proven route from it to the panel buffer. ~30 fps is the ceiling of the CPU raster
  (`docs/14-from-6-5-to-29-7-frames-per-second.md` § 14.1).
* **Panning or page-flipping the framebuffer**: `FBIOPAN_DISPLAY` returns `EINVAL` on this kernel even though the
  driver reports `ypanstep 1 xpanstep 1 virtual 1440 lines -> 3 pages of 480`, so partial writes go into the visible
  page and no flip makes them safe (`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.5, correcting
  `docs/14` § 14.2).
* **Dimming the panel**: there is no *backlight class device* — `/sys/class/backlight` exists but is **empty** — and
  no level between off and on has been shown to do anything. The brightness is the *leds* device
  `/sys/class/leds/lcd-backlight/brightness` (`max_brightness` 255), and it **does** drive the lamp:
  `gpio-96 (lcdc_bl_en)` in `/sys/kernel/debug/gpio` is the file that proves it. What this bullet used to say — "there
  is no backlight, and writes to that node change nothing on the glass" — was wrong, and the practical consequence is
  that **a `blank` of the panel leaves the lamp burning**, so standby writes **both** nodes: `4`/`0` to
  `/sys/class/graphics/fb0/blank`, then the lamp to match, the lamp last in both directions
  (`docs/16-the-standby-light-that-stayed-on.md` §§ 16.3, 16.6). The blank node still **reads back empty**, so `cat` is
  not evidence of anything, and `FBIOBLANK` must not be used because opening and the last close of `/dev/fb0` are
  themselves lcd events (`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.1). Between those two ends there
  *is* a usable level: `/data/lucina/settings/brightness` is a percent of the node's own `max_brightness`, re-read once
  a second, with standby keeping 0 — and that directory is made by the panel itself, because **no part of the boot
  creates it**, which is why the saved setting before serial 17 could not be written at all
  (`docs/17-the-setting-nobody-could-write.md` §§ 17.1–17.3).


## Layout

A `docs/NN` title carries the date span of the session the document was written from. Sections added by a later release
are appended in place and carry their own date, so the span is not the age of everything inside it: `docs/19` is titled
"→ 2026-12-08, 23:53" and § 19.6 of it is dated 2026-12-11.

| Path | Contents |
|---|---|
| `AGENTS.md` | short directives for AI agents |
| `docs/01-device.md` | hardware facts: partitions, memory map, kernel config, devices |
| `docs/02-boot-chain.md` | LK facts from source: fastboot boot/flash, ATAGs, page size, unlock |
| `docs/03-root-diary.md` | every root route tried, with evidence and why each failed/worked |
| `docs/04-dump.md` | how the dump was taken, what is readable, the 8 unreadable partitions |
| `docs/05-lucinaos.md` | LucinaOS port: boot image format, Phase 0, next steps |
| `docs/06-drivers.md` | kernel/driver analysis: addresses, symbol map, Ghidra/objdump recipes |
| `docs/07-usb-bring-up.md` | USB device mode: the RAM-boot loop, stages S0–S4 on silicon, the write-back bug, what is still open |
| `docs/08-wifi-and-panel.md` | the LCD (geometry, RGB565, the panel-off-on-last-close trap) and the AR6003 Wi-Fi bring-up, with the measurements and the dead ends |
| `docs/09-adb-and-the-two-channels.md` | the vendor `adbd` on the cable and Wi-Fi in `/init`: the four bugs the live boot logic had, the two host-side traps, and how the boot loader is reached |
| `docs/10-the-flash-write-is-a-bootloader-job.md` | the update onto the flash: why Linux-side `nandwrite` produces unreadable NAND here, the empty-`nanddump -n` trap, the missing OOB ioctls, and the verified cold boot of `/init` as PID 1 |
| `docs/11-data-the-only-thing-that-survives.md` | `userdata` as UBIFS at `/data`, what is proven to survive a reboot, the apps installed there, and the one-character `/proc/mtd` bug that cost three flashes |
| `docs/12-diana-on-the-glass.md` | Diana's own UI on `/dev/fb0` (density, identical renders on both machines), the slot-less digitiser, the six measured evdev rules, and the two framing defects they exposed |
| `docs/13-an-app-update-system-that-never-writes-flash.md` | `lucina-appupdate`: the verbs, the Partition refusal, the signing and the 23-character name gate, the atomic replacement path, the install that killed itself, five installs including three by tap, and the `EPIPE` abort |
| `docs/14-from-6-5-to-29-7-frames-per-second.md` | the frame-rate work: no vsync, the raster was the cost, the retained canvas and the deadline tick, the load it buys, and the two reports that turned out to be false |
| `docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` | the phone drawn at 360 dp with fewer elements, `lucina-standby` wired to the glass through `/sys/class/graphics/fb0/blank`, the idle frames that now draw and write nothing, and the `FBIOPAN_DISPLAY` claim that turned out to be false |
| `docs/16-the-standby-light-that-stayed-on.md` | the backlight this repo said did not exist: reading the running kernel with no `/dev/mem` (mknod, kallsyms, objdump), `gpio-96 (lcdc_bl_en)` as the witness, the write that looked swallowed and was only 0.1 s late, and standby's second node |
| `docs/17-the-setting-nobody-could-write.md` | why "the setting does not work" was a missing directory (`/data/lucina/settings` is created by no part of the boot), the panel publishing the numbers it runs, brightness as a percent of the node's own `max_brightness`, the flag that pins a knob, and serial 17 |
| `docs/18-the-average-was-the-bug.md` | the animation benchmark: what an average hides, `FRAME_BUCKETS`/`ms_worst`/`over`, the rest / wiggle / swipe passes with one panel at a time, the blend tables and the finger-wide dirtiness and the bytes-per-frame fixes, the serial 17/18/19 table, the run that had to be thrown away, and what is still slow |
| `docs/19-a-test-suite-that-runs-on-the-phone.md` | `lucina-apptest`: the seventeen-verb suite language (the count `explain` prints) and the runner that executes it **on the handset**, the three refusals (no flash name, settings-only writes, `execve` not a shell), the report that keeps going and names its basis, the eight suite files and what the phone answered at serial 40 (boot **8/33**, glass **23/232**, net **6/52**, radio **2/59**, appupdate **9/141**, timesync **4/48**, tailnet **5/53**, template **10/37** with its byte pin red by design), and the four things it found — including that the panel's `frames` are loop ticks, that a watched case gets no report at all, that a suite can go red because a *different* feature's control moved the routing table, and that a `known-fail` parked for ten releases was really this runner's 2,000-character capture limit (`exec.rs:288`) meeting a 54,855-byte `/init`; § 19.9 is the same three lessons applied *before* writing the clock and tunnel suites, plus why a status field is not a wire and why identity on this handset is a digest and not a `diff` |
| `docs/20-the-second-lamp-and-the-turn-made-of-copies.md` | serials 20–22: the keypad lamp as a **second PMIC channel** (`255`/`255` awake, `0`/`0` after standby) and the blank that reaches neither a second time, the panel's report reborn as a 5 s/60 s window with `ticks`/`dark`/`drew` — which is why every `fps` in `docs/14`–`docs/18` is a tick rate — the page turn composed with row copies instead of `blit` (4.1–4.6 fps → 18.4–22.2, 200.36–236.22 ms → 36.24/37.96/44.39), the **155 ms** this first claimed for four decorations and now attributes to `blit` over two whole pages (`docs/26` § 26.8), the `--panel-parts` tables that name what is left, the four defects the suite had and the handset caught, serial 22's digests and unchanged previews, and the Cortex-A5 that always had an FPU |
| `docs/21-an-inventory-of-motion-and-the-400-ms-first-tick.md` | `--panel-anims`: twelve animated elements, a page turn, a wake and the update card, each fired by its real gesture and timed tick by tick through the panel's own `Composer::frame` — the build page nearly fits a 33 ms tick (26.28–32.74 ms) and every agenda and notification element does not (39.07–52.16 ms, 9–13 fps); **at rest nothing repaints** (16/16 idle tails, 0 px of `EveryFrame` areas); a turn's first tick is **385–408 ms of `Backdrop::ensure` blur** (259.384 ms, 1688.7 ns/px, 6.7× a whole page), which is why the turn into the page with `backdrop: None` opens at 56 ms and why the wake is 380.9 ms cold against 28.29 warm; and a frame **in motion is a whole page** (an area costing 1.252 ms animating at 46.97 ms a tick, areas' sums above the page on all three), so the lever is soft edges over photographs — 862.4 ns/px of shadow, 634.8 of scrim, 582.5 of photo blit — not another rect. § 21.8 executes fix item 1: the bake moved onto a still tick, turning a turn's first frame from 381–392 ms into 46–48 ms and its worst tick into 68–88 ms on the handset, while the control turn into the page with no photograph stays inside the noise |
| `docs/22-serial-24-on-the-glass-what-an-install-has-to-prove.md` | the deploy of § 21.8's fix: bundle `d008bc25…` and member `lucina-app-glass 3205728 af0fd89a…` signed by the baked key `1917f5ee6197c1fd`, the 23-character member-name gate that rejected the first file name, the install that reported four successes and still left the glass dark (`no supervised try left` — the `restart.rs` remedy is in the repo but not in the updater on the phone) and the `setsid … --panel /dev/fb0` line that recovered it, the two proofs that the running bytes are the installed ones (`/proc/<pid>/exe` with no `(deleted)`, plus `pre-drawn on an idle tick` at 758/93 ms), the turn measured **on the shipped build** (worst frame 54.5/59.4 ms, **0 frames over 100 ms**, against serial 23's 125–162 ms and 385–408 ms opening tick; settled page still 0 draws; the three certified previews unchanged), the suite at **13 pass / 1 FAIL then 14 pass** with the reason the storm threshold was not loosened, and the provenance caveat that another lane's uncommitted `lucina-glass` work is inside this binary but not in the merged tree |
| `docs/23-the-web-on-the-handset-and-the-116-mib-that-ruled-the-engine-out.md` | the web on the handset, and the arithmetic that ruled the desktop engine out: **133,599,760 B** standing at 63,320 KiB and peaking at **118,888 kB of RSS to draw one 890-byte local file** against `MemTotal: 155420 kB` with `SwapTotal: 0 kB` — flash is the weak argument (37,364 KiB free, but 68,644 KiB of it is staged payloads) and RAM is the strong one (**no clean-up buys 116 MiB**), and that build is not a harness build either — so `lucina-net` is the arithmetic (ureq/rustls, `MAX_BYTES` 512 KiB, a scanner over bytes, a font-agnostic column with one touch area per link per line, 33 tests) and `lucina-app-net` is the screen (**1,790,684 B, 1,444 KiB resident, 34 ms a whole screen**), after the four defects only a real render showed: the eaten inter-span space, the doctype read aloud, the bullet drawn as `..`, and `a && ui.button("Keep") else ui.button("Quit")` drawing **both** keys; the `--read`/`--render` doors and the `args.next()` trap, the tar-over-ssh install that first shipped the **archive** (1,802,240 B, ELF header at offset 512), the panel's three pages and the `read(2)` lag that faked a frozen screen, a live HTTPS fetch on armv7 whose framebuffer page 0 matched the host render at **100.00 % of 153,600 px, worst channel error 0** — and what is not proven: no eyes on the LCD, nothing launches the app, no keyboard to type an address with, no NAND partition written |
| `docs/24-the-reading-library-on-the-memory-card.md` | the reader's second door: a page opens off the memory card through `file://`, with **no new binary and no daemon**, because `/init` mounts the card at `/mnt` on every boot. `fetch::get` became **`fetch::open(url, /* allow_file */ false)`**, which takes the caller's word for whether a human chose that address; `file_path()` strips the scheme, requires a leading `/` and percent-decodes; `read_local()` is bounded by the **same 512 KiB `MAX_BYTES` as the wire**, so a card is not a way around the cap; a folder answers *"is a folder, not a page"*, a missing file answers *"no page at …"*, and an unknown type is named and refused rather than drawn as markup. The spine is the rule, **enforced twice** — `load()` refuses synchronously before any thread starts, `fetch::open` refuses again: **the person** may name a local address, the shelf and a page already on the handset may, **a page off the wire may not link to local storage**, because typing an address is a choice and following a link is not. `absolutize` accepts a `file` base and keeps `file:` hrefs, and returns `None` for a protocol-relative `//x/y` since there is no host to inherit; `scripts/startim1-library.sh` turns this repository's published documents (pandoc `-f gfm -t html5 --standalone`) into `/mnt/lucina-library/diana/` — 25 files, **864 KiB** — plus a 5,148-byte index of **relative** hrefs (928 KiB for the whole `/mnt/lucina-library`, because vfat rounds every allocation to its 32 KiB cluster) and one top page whose every figure was measured live off the handset, so **re-running it is how it stays true**; it writes no flash and removes nothing. The shelf is `/data/lucina/net/shelf.tsv` at **17 rows**, three card rows first (library index, document index, this boot's log at `file:///mnt/lucina-boot.log`), then 14 web rows each read on the handset. Proven: **1,796,092 B** at `sha256 e8b2f1fead769a3767d84504eb2ab759cd0d4ee0987e20afa54e315073430071`, mode 755, digest identical at both ends; `--read file:///mnt/lucina-library/index.html` → `10 blocks, 3 links, 4404 chars: What this handset holds`; `startim1-net.suite` **6 cases / 47 steps / 6 pass** on the handset; **40 + 12** host tests — and the last edit before the build was a `collapsible_if` clippy fix carrying no behaviour that moved the digest while the size held, which is why the suite pins a digest and not a size, and why the same gate runs shellcheck — a `printf` whose argument hung on a different line than its `%s` had been generating an index page with empty holes where its figures belong. Admitted plainly: **no audio path in the running kernel** (`/dev/snd`, `/proc/asound/cards`, `/dev/lucina-audio-ctl` all absent), so the music player and the voice recorder cannot work at all; **8,968 kB free and no swap**, so the photographs on the card were never attempted; the note exports on it are ink fragments, not prose — which is why the installed data is text, and no file a person keeps on that card is named or measured here |
| `docs/25-what-a-rebuild-is-not-and-a-rollback-that-read-its-own-source.md` | what *"fix those then"* found, and the half that turned out to be impossible: **a rebuild is not the artifact** — two builds of the commit serial 19 was cut from give 1,558,740 B (`diana`, stripped) and 3,164,184 B (`release`, 12 B short of the installed 3,164,196 B), and the pair differs in **386,047 bytes, the first at offset `0x20`** inside the ELF header, so with no recorded toolchain **serials 17 and 18 are unrecoverable** and no bundle was stamped with a serial it cannot prove (`make` *is* deterministic — the rebuilt serial-19 bundle equals the published digest, which is why the earlier "it is only a re-signed fixture" line is retracted here). Then the rollback, read off the phone before touching it: `apps/previous` held serial 24's own bytes while the state file named 23, and `staged/23` held the right bytes all along — **the verb refused the copy it had**, and `status` printed the capability it had never checked. Two bugs, the second invisible because the first always fired first: the source was chosen by directory instead of by hash, and pass two wrote the backup **before** reading the restore file it restored from. Fixed by `source_of()` hashing both candidates, parking the `.new` sidecars before the backup, `rollback --check` and a `status` that computes its sentence; **58 crate tests, 55 → 58**, three of them executing `rollback` to success for the first time. Serial 25 (`3,841,542 B`, `f9d1f84f…`, key `1917f5ee6197c1fd`) carries the glass unchanged at `af0fd89a…`, was installed over the cable and proven **both directions on the handset** (25 → 24 → 25, `--check` first, nothing written to flash), and the suite gained a first case that is a relation not a value — `grep` of the state file against the pinned digest — tested by sabotage with a zeroed pin so the guard is seen to fail: **9 cases, 50 steps, 9 pass** |
| `docs/26-three-keypad-nodes-a-blinded-log-and-the-floor-that-was-a-coin-toss.md` | five releases in two hours, four defects in the harness, and the audit the Owner asked for. The **profile A/B** first: same code, same phone, three runs — `--release` 44.73 ms a drawing tick against `diana`'s 52.66 (+18 %, worst +87 %, warm first frame 2.1×) at **identical 118,810 px per tick**, so `opt-level = "z"` is paid for in the frame: **daemons on `diana`, the panel on `--release`**. Then the suite's own failures, none of them the panel's fault in the way the message said — **`event2` carries HOME/MENU/BACK/217, `event3` the volume pair, `event6` the power key**, and a 2.6.38 kernel drops an injected code outside the node's `B:` mask while `write()` returns the byte count, so three "passing" cases had been asserting silence; the panel logging **`brightness 3 %` for a drag to 4 %** because it re-derived the percent from the node value (255×4/100=10, 10×100/255=3) — a percent is a request, so it is stored now; **an updater that restarts the screen onto `/dev/null`**, which left every `log` step asserting against a file the running panel never wrote, and the ordering law that release *N* runs *N*−1's restart code (proven by walking serial 29 back to 28 and reading `fd/1`); the volume case asserting a `lucina-audio-ctl` error **that had never occurred once in the log**, because `fs::write` *created* a 10-byte regular file at the node instead of failing. Plus **`ticks >= 100` measured 89 / 112 / 97 / 115 on one binary** — a 20 fps floor inside a case that also asserts 12 fps, in a project that calls 18.4–22.2 fps good — now 60, with the expensive number kept (46.84 ms draw, 152,818 px = **99.5 % of a page every tick**), and the `tee` that does not exist on this busybox, replaced by a runner-side mirror that survives a stream which dies mid-run (**a transcript with no tally can no longer be read as a pass**). And the audit: **36 charges, 8 published sentences whose evidence does not carry them** — the 515–1382 ms swipe outliers with **no artifact anywhere** behind them and a circular citation, "~380 ms" that belongs to a host-only instrument while the glass says 579 ms, 155 ms attributed to four decorations when it is the price of two whole-page blits, the "two independent confirmations … of the same artifact" — plus **`/proc/loadavg` 8.05 at rest against 11.8 % of one core** and 8 vendor clients in `D`, which refutes a published cause in four seconds and disqualifies load average as a busyness signal here. Three charges were rejected after reading the source, and they are recorded too |
| `docs/27-the-tile-that-took-the-light-and-the-web-that-joined-the-release.md` | the five faces the Owner named — shade, notification cards, app drawer, device face, power key and its menu — inventoried against the code on the handset rather than a screenshot: all five were already drawn, and **none of them was asserted on the glass**, so the sheet now logs `apps: 2 tile(s), 0 reported a problem`, `device: 12 row(s)`, `device page 1 of 2` then `2 of 2`, `cards: 2 shown, 1 rejected` and `sheet: reboot armed, press the tile again within 5 s`, and the two gaps are named with their cause — a **flashlight has no node** (`/sys/class/leds/` is `lcd-backlight` and `keyboard-backlight` and nothing else) and **airplane mode is unbuilt, not blocked** (`wlan0` is there; `SheetAct` has no variant that takes it down, and `grep` for `airplane\|flight\|torch` in the panel returns two unrelated hits). The power menu is **three tiles**, Screen / Reboot / Cancel — `"four tiles, two act"` was invented against a mental model of Android, appears in neither repository and is recorded as invented. Both lamp defects came out of a `FAIL` and not a screenshot: **the tile that darkened the glass lit it again on the same frame** (`touched` set by the press and read back by `idle.input`), and after that closed, the finger's **lift** did it too — 35 and 36 each shipped one half of the fix, and the pane now carries *who* reached the light (`BY_KEY` against `BY_TILE = "the sheet's Screen tile"`) so a case can blame the right control. Then the card writer (`lucina-app::notify`, `lucina-notify`, the spool, `quote`/`sanitize`/`id_ok`) and the quoting story that was wrong: the obstacle is the suite grammar — `tokenize` (`suite.rs:636`) treats a quote as a delimiter and never emits one — and `{id:suite-broken,…}` is a deliberate malformed fixture, not a bug. Three releases through the updater — 35, 36, 37 (`net.bin` at 4,676,704 B `7750c4fa…`) — and the finding that **a release record is a delta**: `state` named the panel until 37 replaced it with the reader's one line, which is what turned both suites' drift guards into a two-move invariant (the record claims the bytes, the flash hashes to them) and made `rollback --check` name **two different provenances in one restore** (`from its staged copy`, `from apps/previous`) — the mixed case `docs/25`'s hash-comparison fix exists for. LucinaChat stayed outside that model at 7,771,880 B against `record.rs:44`'s 6 MiB per member, installed by hand with the previous build parked. And the device list, told straight: **`startim` is written in `/data/lucina/settings/device-name` and the sign-in is pending** — `lucina-account status` answers `SigningIn`, `token on disk: false`, `no answer to 5 codes` — so the handset is named, not yet visible in Secretary. Four claims taken back, one of them a suite tally reported from a stream that had merely ended; the numbers that replaced it are read out of files on the phone: glass **23 cases / 231 steps / 378 s — 23 pass** (`rc` = `0`), net **6 / 52 / 1 s — 6 pass**, appupdate **9 / 124 / 9 s — 9 pass** |
| `docs/28-airplane-mode-the-clock-that-ends-it-and-the-tile-that-moved-two-others.md` | the gap `docs/27` named as *unbuilt, not blocked* gets built, with the requirement the Owner put on it — a radio control that cannot leave the handset unreachable. Four levers were checked on the device and one answers (`/dev/rfkill` is absent, the supplicant has no `ctrl_interface` and `docs/08` says why that is not reopened for a tile, every `rmnet` reads down with nothing driving it, `wlan0` reverses in **0.06 s** and answers ssh over the air **0.19 s** later with `wpa_supplicant` never having stopped): `/bin/busybox ip link set wlan0 down\|up`, a **120 s** wall-clock deadline in `/run/lucina/airplane-until` (tmpfs, so a reboot clears it; clamped on inherit, so a hand-written mark cannot stretch the window; armed even when the mark cannot be written, because the fail-safe direction is the one that costs less), and `operstate` read back so the log quotes the kernel and not its own intent. The tile went **second** in the power menu, not last — risk order — which moved the reboot and cancel tiles and is why the glass suite's coordinates and the host test's `tile(1)` changed: *a claim that does not move when the geometry moves was never measuring the geometry*. Three installs — 38, 39, then **40** — because the edits kept landing after the previous release went on, and 40 has a different cause: the first two green runs certified the *link* and said nothing about the **default route**, which `ip link set wlan0 down` takes with it and `up` does not hand back (the default is static, added once by `scripts/startim1-wifi.sh:74`, and this stack has no DHCP client to notice its absence), so the handset answered on its own LAN and nowhere else while every step in the suite stayed happy. It surfaced by re-running the *other* suites: `startim1-net.suite`'s TLS case answered `Network unreachable (os error 101)` on reader bytes that had passed that case hours earlier. Fixed test-first — the route and packet steps went into `startim1-radio.suite` and were run against the release already on the flash, serial 39, which answered **2 cases, 57 steps in 167 s — 0 pass, 2 FAIL** — and only then did `radio.rs` start reading the gateway out of `/proc/net/route` *before* the cut, carry it in the mark as `"<until> <gateway\|->"` (one-number marks from the previous release still read, and a give-back with nothing recorded says so instead of leaving the phone subnet-only in silence) and re-add it after the link, re-reading the table before claiming it worked. Against serial 40: **2 cases, 59 steps in 167 s — 2 pass**, report `56565e82…` read off the handset, including **130 s in which nothing touches the glass** and the radio comes back anyway (`radio given back by its own deadline`), and a final `ping -c 1 -W 3` whose `1 packets received` left the handset and returned after a tile cut it, with no route typed by a hand since. `startim1-net` (**6/52**), `startim1-appupdate` (**9/141**) and `startim1-glass` (**23/232**) are green on 40 as well, each digest read from the phone's own report file. The delta rule of § 27.4 also arrived from the other direction (39's record names the screen again, so the reader's claim had to move back onto `staged/37`). A run interrupted on purpose supplied the demonstration the suite could not stage: a mark reading `1796770545 -` — a deadline, and no gateway to promise — the panel raising the radio on its own clock with nothing watching, and a log line declining to claim a restore it never made. The window also caught a defect in this project's own runner: a case header printed its **timeout** where the eye reads duration (`run.rs:100` says `timeout 300 s` now) — the cause-X-evidence-Y shape, arriving in the tooling rather than in a claim about the hardware |
| `docs/29-the-clock-and-the-tunnel-the-two-shipped-apps-nobody-had-tested.md` | `docs/19`'s open list closed for two of its three apps, with no build and no flash while the queue held every long job: **`startim1-timesync.suite`** (4 cases, 48 steps in 17 s — 4 pass, three runs) and **`startim1-tailnet.suite`** (5 cases, 53 steps in 20 s — 5 pass, four runs, **one identical report digest** `3a833ab8…` because no step prints the wall clock). The clock suite never got its `dmesg` step: `dmesg \| grep -c lucina-timesync` is **5** and `dmesg \| head -c 2000 \| grep -c lucina-timesync` is **0**, so the capture limit that cost the boot suite four releases was measured before it was written down, and the clock is proved through its own `--once` door. Its fourth case is `docs/28`'s route fix measured from the consumer: radio down → `--once` exits **1** with no output (`gateways()` finds no default, `round()` returns before dialing), one press on the tile → `clock set from <gateway>:123, moved by 0 s`. The tunnel suite was delivered *through the tunnel it tests* — `--bridge 22=127.0.0.1:22` is what makes that ssh possible — and it does not assert `control_connected`, which was watched reading **`true` in all thirteen samples** across a 130-second airplane window in which `operstate` was `down` and the table had no default line: a field the app writes is what the app believes, so reachability comes from the `ping -c 2` answering `2 received` and the run's own delivery, both from outside the phone. Five gaps fall out: `/tmp/tailnet.log` (288,477 B) and `/tmp/timesync.out` are logs in the ramdisk root, so the reboot that would need them erases them; the tunnel is inbound-only (`ip route get 100.64.0.1` answers `dev wlan0`, a ping from the handset to a peer is 100 % loss while the same peer answers in 4 ms from the host); the seventeen names in `/run/lucina/tailnet-hosts` have no reader; no staged record from 19 through 40 names either binary — two shipped apps are outside release management; and at 23:50:03Z an `ssh` over the tunnel **hit its connect timeout while the node's own status file read `control_connected: true`** (`last_error`: DERP silent), with `wlan0` up, a default route and sshd listening — the next attempt, 17 s later, worked, so the window's start and end are unknown and nothing in the stack notices one. Plus the identity check that had to stop using `diff`: this handset's `busybox diff` segfaults, exit **139**, like its `awk`, and a crashed comparison prints nothing — so repo-vs-handset is a digest (`be1fe741…`, `5966c03f…`) |
| `docs/30-the-mark-on-the-band-and-a-box-that-cut-its-own-badge.md` | the airplane mark on the status band, and the box that was cutting its own badge. Why the mark belongs on the band and not in the sheet (`docs/28`'s window is 120 s and the menu that made it is closed for nearly all of that), the band's ink measured before anything was drawn (clock 27..54 dp, signal bars 268..285, Wi-Fi arcs 290..306, battery 314..339 — which is why the mark is at 180..214 and not beside the radios), a **boolean and not a countdown** (`Live::Airplane`, keyed on `Tick.airplane`, because a per-second mark is 120 repaints per window: the host test drives all 120 frames and the box is drawn once), one door that flips it (`sync_radio`, inside the same read that already logs the radio words), and the picture made **on the handset** by the installed binary's `--preview` — 30,028 B, sha256 `830e60d6…`, the same bytes from the host at 07:44Z, from serial 41 at 07:50Z and from serial 42 at 08:12Z. Then the half nobody planned: a `FAIL` in this project's own gate that turned out to be a shipped defect. The `notify` box was 16 dp wide around a mark whose measured extent is 269..306 dp, so the unread badge was **clipped by its own invalidation area** — 95 px of it outside the box, 110 px of difference between the master and the dirty render on the arriving frame and 0 on the clearing one, and **not one of the 114 host panel tests that ran before this change had ever set `Tick::notes` to a non-zero value**. Widened to 46×24 dp (15×15 px → 42×22 px), proven with the box back at its old width first. Plus the run that went red for a reason sitting in the suite rather than the phone: the same 82 steps against serial 42 answered **1 pass, 2 FAIL** because `radio::apply` reads `operstate` **once**, at the instant after `ip link set wlan0 up` returns, and that instant said `dormant` three times out of four — a gate quoting the fastest of three readings was quoting a moment, and the needle moved to the clause that survives it |
| `docs/31-the-envelope-every-kernel-change-and-app-has-to-fit.md` | the reference sheet the Owner asked for: every limit and measured number a kernel change or a new app has to fit, with the command that produced each one and a re-measure block at the end. The four config symbols that write code for you — `CONFIG_HZ=100` (the tick is 10 ms, so a 33 ms frame budget is timed on a 10 ms clock and every `poll`/`nanosleep` timeout quantises), `PREEMPT`+`PREEMPT_RCU`, `VMSPLIT_3G`/`PAGE_OFFSET=0xC0000000` with `HIGHMEM` unset, `LOG_BUF_SHIFT=18` (256 KiB of ring, wrapping from boot — why `dmesg` is blind to late events) — plus `MSM_DEBUG_UART_NONE` and `MSM_PM_TIMEOUT_HALT=y` as the harshest pair on the sheet: a hung resume path here is a black, silent, unreachable device with no trace. The core clock, finally settled from `cpufreq/stats/time_in_state` rather than argued: six OPPs, and this boot spent **29,344,600 ms at 1,008,000 kHz against 1 ms at 600,000** with `total_trans` **1** — so the ~600 MHz and 116 MHz figures elsewhere in the corpus are an OPP and a different clock, not what the A5 ran at. Memory as the binding constraint (`MemTotal` 155,420 kB, **`MemFree` 2,752 kB** against `min_free_kbytes` 1,635, no swap, `CommitLimit` 77,708 kB, `threads-max` 2,399, `allocstall` 884 and `pgscan_direct_normal` 30,168 — the direct-reclaim path is *live*, which is what §31.2's candidate list is made of). The glass table, four releases of the same case side by side: `draw_ms` steady at **11.27–12.67** across five runs while one release, from two copies of the suite with identical executed steps, answered `worst_ms` **142.7 — FAIL — and 55.2 — pass** forty minutes apart, because the gate is a maximum taken from ~45 samples and it flips without anything changing — so the gate moved onto the buckets that same block already counts: `p90_ms <= 100`, picked over `p99` because at n ≤ 100 the 99th rank *is* the maximum, with the three serial-42 windows tabulated and all **5,662** blocks in `panel.log` tallied (0 unreadable, the under-33 buckets equalling `drew − miss` in every one) to show that 41 % of windows contain a frame over 100 ms, that 107 of the 588 gate-sized windows had a **single-frame** tail, and that the percentile fails 18 windows including **7 the 120 ms maximum passed**; re-measured off the phone on the same installed panel at 10:02Z — 23 cases, 232 steps, 23 pass, `1277c11e…`, and again at 16:18Z on the next revision of the runner, 23 pass, `5573efad…`. The ~130 ms of uncounted non-drawing time is still **intermittent**, its cause stays unproven, and it is now deliberately outside what the suite measures. Six LED nodes where `docs/27` §27.1 published two — five of them on `platform/pmic-leds` (PMIC sinks, moving no GPIO, byte-identical gpio dump `8f42b5f8…` at 255 and back), each with `blink` and **no `trigger` file**, and `/sys/class/backlight` an *empty class* — with the erratum added to `docs/27` and the open question ("does any of them emit light") kept in §31.12 rather than resolved by assumption. Seven input nodes identified by decoded `capabilities/*` rather than by which fd the panel happens to hold; the storage chain from 1,400 PEB to 1,381 LEB × 126,976 B to **38,324 kB free on `/data`**, and `panel.log` measured growing **645 B in a 75 s dark window** — about 11 MB/day lit, which is the deadline nobody was carrying. The release format's hard numbers (24 max members, `NAME_LEN` 24 so a name is 23 characters, a *refusal* rather than a truncation, 6 MiB per file) and the coverage audit that came out of them: **23,161,847 of 32,282,923 installed bytes — 71.7 % — are named by no record the phone still holds**, and `chat.bin` at 7,771,880 B is both named by zero records and physically over the cap. Then the instrument, because it lies more often than the handset does: `busybox awk` and `busybox diff` segfault at **rc 139**, `ls`/`cat` exit **0** on a missing file, there is no `/bin/tee` and no `/bin/zcat`, `grep -c` prints `0` and exits 1, the runner keeps the first **2,000** characters and a **160**-character one-liner, `run` is `execve` and not a shell — and the refusals are **a wall, not a sandbox** (`docs/19` §19.7). Closes with what is impossible (a hardware refresh-rate read on video-mode DSI, a vsync callback, ftrace, a debug UART, swap, a lux value from a sensor that faces outward, suspend as a proven state), what is merely unproved, and the eight-line block that re-derives the sheet | the panel's contents, rendered from a `/dev/fb0` read-back over the WLAN — a render, not a photograph |
| `boot-logs/lucina-lcd.png` | the panel's contents, rendered from a `/dev/fb0` read-back over the WLAN — a render, not a photograph |
| `tools/` | root exploit, dumper, OTA signer, build script |
| `firmware/` | boot.bin, recovery.bin, zImage, Image.raw, ramdisk, MANIFEST, SHA256SUMS |
| `kernel/` | kallsyms.txt, symbol index |
| `scripts/` | LucinaOS boot image + packer, and the RAM-only Wi-Fi bring-up (`startim1-wifi.sh`) |

## Legal / provenance

Everything here was produced from the owner's own handset, by reading it. No third-party exploit binary was
shipped: `tools/diagexp2.c` is our own implementation of the publicly documented CVE-2012-4220 primitive
(advisory: CodeAurora multiple diag/kgsl issues; prior art: Hiroyuki Ikezoe's `break_setresuid`). The vendor
kernel and boot images are the owner's device firmware, published for interoperability and preservation.
