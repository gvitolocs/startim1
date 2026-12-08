# 15 — 360 dp, fewer elements, and a glass that goes dark by itself (2026-12-06, 10:15 → 10:30)

The owner's three words were "finish it still lags", "the layout of the interface is too complex … put less elements
but bigger" and "the screen should turn off when inactive check how our standby works". All three are on the handset
now, shipped through `docs/13`'s update system as **serial 14** and **serial 15**. Nothing here wrote a NAND
partition: both went into `/data/lucina/apps`.

## 15.1 Standby was already solved, in a crate, and the panel now uses it

`lucina-standby` is the existing answer — `#![no_std]`, `forbid(unsafe_code)`, its rules proved in
`verification/juno-standby/rules.rs` — and the panel was not talking to it. `crates/lucina-app-glass/src/screen.rs` is
the seam: a `Glass` that owns the node and an `Idle` that owns the state machine, so the timing decisions are the
proved ones and this crate only translates them into writes.

The node is `/sys/class/graphics/fb0/blank`: `4` runs `mipi_hx8357_lcd_off`, `0` runs `ili9487 reset` plus
`mipi_hx8357_lcd_on`. Three things about it are worth knowing before anyone tries to improve on it:

* **It reads back empty.** The panel therefore keeps its own idea of whether the glass is dark and re-probes by
  writing, not by reading. `cat` of the node is not evidence of anything — the same sysfs silence as
  `docs/08-wifi-and-panel.md`'s `lcd_off`-on-last-close trap, where `blank` reads empty and `state` reads `0` while
  the glass is dark.
* **`FBIOBLANK` is deliberately not used.** Opening `/dev/fb0` and the last close of it are themselves `lcd_on` /
  `lcd_off` events in this driver, so the ioctl would fight the panel's own open handle and blank the glass when a
  process exits. Writing the sysfs node is the only path that does not disturb the framebuffer owner.
* **The backlight is a node, and `blank` leaves it burning.** `/sys/class/backlight` **exists but is empty**, which is
  why the handset's brightness is the *leds* device `/sys/class/leds/lcd-backlight/brightness` and not a backlight
  device. This bullet used to read "there is no backlight … changes nothing on the glass": that was an inference from
  an empty directory and from nobody having read the pin, and it was wrong. The lamp is real, it is on that node, and
  writing `4` to `blank` runs `lcd_off` while the lamp stays fed — `gpio-96 (lcdc_bl_en)` in `/sys/kernel/debug/gpio`
  is the file that says so. What was being reached for is still true in a narrower form: "dim" as a level is not the
  interface here, since what is measured and shipped is `0` and `255`, one write per transition. Both nodes, the
  values, and the way `lcd_off` was proved not to call the backlight are in
  `docs/16-the-standby-light-that-stayed-on.md` §§ 16.2–16.6.

`Glass::open` probes by opening the node for write rather than by blanking and re-lighting, so starting the panel does
not flash the screen; a node that refuses to open is reported as "never dark" and the panel runs unchanged. The knob is
`--screen-off <minutes>`, default 1, and `0` means never. Since `docs/16-the-standby-light-that-stayed-on.md` § 16.6
the `Glass` of this paragraph owns **two** nodes, probed the same way, with the lamp written *after* the blank in both
directions — put out once the controller is down, and fed again after the 430 ms of reset + `lcd_on`, so a wake reveals
the picture rather than the driver coming up.

Three rules from the proved core are what make the behaviour correct rather than merely plausible, and all three are
tested in `src/screen.rs` (20 tests, of which the four `docs/16-the-standby-light-that-stayed-on.md` counts are about
the lamp and the five `docs/17-the-setting-nobody-could-write.md` counts are about the settings) against temp dirs and
`/nonexistent`:

* the off timer counts from the **later** of the last input and the last hold's end, so a card that was busy cannot
  eat the next idle period;
* a **display** hold keeps the light on — `Idle::hold(card_busy, at)` is edge-triggered, `take`ing and `give`ing a
  `Kind::Display` hold as the busy set changes;
* `refused(s, now)` retimes without touching `screen`, which is why `Idle::activity` while dark moves the deadline
  but cannot light the glass: words alone do not wake a handset, a touch does.

## 15.2 Fewer elements, bigger: the panel was drawing the wrong size class

The handset's own report is the first line of every run:

```
panel: msmfb30_80301 320x480 at 16 bpp -> canvas 320x480 px = 360x540 dp at 0.889 px/dp
```

`panel.rs` used to set `DESIGN_W = 480.0`, which told a 320 px canvas that it was 480 dp wide — a *large* window class
by rule 13 of `docs/design/phone-concept.md` (Diana's own tree, where these crates live), on a phone. The design doc
has always said the Diana phone is 360 dp, compact, one column; the panel simply was not doing that (the density table
and the reasoning in `docs/12-diana-on-the-glass.md` § 12.2 are the record of why 480 was taken then). `DESIGN_W` is
now `360.0`, so `k = 320/360 = 0.889` px/dp and the page is 360x540 dp: **every element is a third bigger in the hand,
with no widget changed to get there.**

Bigger alone would have made the page more crowded, not less, so the phone profile also removes things.
`Stage::phone(now)` (`crates/lucina-app-glass/src/stage.rs:24`) builds `Build::phone`, `Agenda::phone` and
`Notification::phone`; the desktop gallery keeps the full concept pages. What the handset now shows, judged from the
rendered PNGs and not from the coordinates:

| screen | before | on the glass now |
| --- | --- | --- |
| Build | LIVE pill, `Phase 2 of 3`, Work/Talks chips, four actions | one head card at (62, 240) with the title, the phase and `76 %`, two actions in the thumb zone at y 400 |
| Agenda | five columns, eight rows, photo behind everything | four columns (`PHONE_COLS`), two rows at (330, 172), one dark plate (§ 15.3) |
| Notification | unchanged | title, one card, pager, two actions — already the right size |

The empty band on Build between the card and the actions is deliberate: at 360 dp the page has room, and rule 8 of the
design doc says so. It is not a missing element.

## 15.3 The agenda's grey chip was the photograph, and only pixels showed that

The first 360 dp render of Agenda looked like a bug: Tue was the selected chip in the accent, and Thu was grey and
looked half-selected next to it. It is not a state the widget has — `DayChips::draw` paints one pill
(`widgets/day_chips.rs:80`), and the chips are all the same `p.glass` fill. The `stairs_in_space` photograph was
copied sharp into the canvas behind them, its bright diagonal crossed the weekday row, and a 47 %-opaque chip over
white reads as grey. At 480 dp the band fell between the rows; at 360 dp it fell on one.

So the phone page takes the blurred plate and a 120/255 scrim over the whole page, and the calendar block gets one
dark surface behind chips *and* grid instead of one behind the grid alone. The desktop page still gets the sharp
photo. This is why the check was done on rendered images: nothing in the code was wrong, and nothing in a coordinate
assertion would have caught what was.

## 15.4 What the areas table cost, and what it costs now

`regions.rs`'s phone tables hold **no `Live::EveryFrame` area at all**. `tests/panel.rs` now pins that as a promise
rather than a preference: `every_box_that_moves_is_in_the_table` fails if any `EveryFrame` area exists, if a partial
frame differs from a live whole render anywhere, or if a frame with no event writes any pixels. The table's first
column is the serial 13 that was installed and run by `/init` before this change.

| | serial 13 (installed, run by `/init`) | serial 14, lit, `--verify` on | serial 15, shipped, live |
| --- | --- | --- | --- |
| frames that did nothing | **0 / 2400** | **694 / 728** | 1754 / 1800 |
| whole-page frames | 12 (1 page turn, 11 "too many areas moved") | 1 | 1 |
| drawing per frame | 28.80 ms | 2.00 ms | 1.22 ms |
| writing per frame | 1.69 ms | 0.35 ms | 0.23 ms |
| rasterized per frame | 16,370 px = 10.7 % of a page | 5,151 px = 3.4 % | 2,832 px = 1.8 % |
| rate | 8.1 fps | **29.1 fps** | 29–30 fps |

`verify 30: 0 pixels the areas got wrong so far` — with verification turned on, on the handset, every 30th frame was
re-rendered whole and compared to what the areas had shipped, and no pixel disagreed. The rate did not fall when
verification was on (29.1 with, 29.2 without), so the areas are being checked against the real thing rather than
against a cheaper proxy.

Two readings of these numbers need care, and one of them is a trap in the report itself:

* **The `fps` line under-counts when the glass is dark.** `frames += 1` sits after the dark `continue`, so a run that
  spends half its time dark divides lit frames by the whole wall clock. The honest lit rate is the `--screen-off 0`
  run: 29.2 fps (878 frames in 30.0 s) and 29.1 fps with `--verify`.
* **A "dark" frame is not a cheap frame, it is a skipped one.** The 597 dark frames of the 120 s run drew nothing and
  wrote nothing; the panel's loop still ran, and the CPU cost of that is below.

At rest the loop is no longer a load on the machine. Sampling the panel's own jiffies across a 25 s window:
**163 → 168 jiffies over 25.0 s of wall clock**, against the 73 % of a core measured earlier the same morning for the
same panel with its areas always live. (That 73 % is quoted here and nowhere else in this repository — no report line
or sample survives for it — so treat the comparison as directional, one window measured against a figure written down
from memory of an earlier one; the 163 → 168 row stands on its own.) (CONFIG_HZ is not readable here — there is no
`/proc/config.gz` — so the figure
is stated as "five ticks in twenty-five seconds", which is what was actually observed, and is under 1 % of a core at
any plausible HZ.)

## 15.5 Panning does not exist on this kernel, and the earlier note said it did

The driver reports exactly what `docs/14` § 14.2 took as permission to believe in page flipping:

```
panel: panning: ypanstep 1 xpanstep 1 virtual 1440 lines -> 3 pages of 480
panel: FBIOPAN_DISPLAY: FBIOPAN_DISPLAY: Invalid argument (os error 22): writing the visible page instead
```

Three pages of 480 lines are *allocated* and the pan steps are 1, and the ioctl still returns `EINVAL`. So the premise
of that paragraph — "the draw goes to the off-screen page and the y-offset is panned" — is false on this handset.

What that leaves is the thing the panel actually does: **partial writes go into the visible page**, with no vsync and
no flip, and the reason no torn frame has been observed is that a partial pass writes a band and the scan-out is in
video mode. It is not proven safe; it is proven *unavoidable by panning*. `FBIOWAITVERTICAL` has still not been
tried, and `docs/14` § 14.1's finding that the DSI/MDP counters are frozen says why a vsync wait may not exist
either.

## 15.6 Shipped, and what proves it

| | serial 14 | serial 15 |
| --- | --- | --- |
| commit | `0c276e29a` | `3a842ec46` (on top) |
| binary | 3,144,964 B `8d8eaa6c1d701b70…` | 3,145,120 B `ce7668f814122233…` |
| bundle | 3,145,792 B `8bbf0d800e4116eb…` | `bf046e4540920650…` |
| version | `2026.12.06-14` | `2026.12.06-15` |

Both bundles are one-member, ed25519-signed with the project release key `1917f5ee6197c1fd` (D-012), and both went by
`lucina-appupdate push --ssh root@… --install` — the handset, over SSH — which re-hashed the bundle on the handset
before anything else (`confirmed on the handset: bf046e45…`), staged it, installed it and restarted what it replaced
(`restart lucina-app-glass pid 32723: restarted by supervisor (pid 1466)`). `state: serial 15 (from 14)`; the rollback
for 14 is in `/data/lucina/apps/previous/`.

Before either was activated, the binary that was about to run was hashed on both sides of the cable and its three
screens rendered on the handset and compared with the host's: `ce7668f8…` on host and device, and the PNGs
`0ee74866cf20fecc…`, `9340e245d01e1b53…`, `bff9d39ade5eb255…` identical on both. Note what those three hashes also
prove: 0 and 2 are the same files serial 14 produced, so the agenda change touched nothing outside the agenda.

The standby cycle on the shipped serial 15, unattended, with the panel started the way `/init` starts it:

```
10:24  panel: screen: /sys/class/graphics/fb0/blank takes 4 and 0, dark after 60 s idle, lit again by input
       panel: first frame 579.545 ms after open, screen build
       panel: screen off after 60 s idle
[37686.104269] mipi_hx8357_lcd_off start      [37686.264246] mipi_hx8357_lcd_off end
       panel: 656 frames dark so far
       (touch:160,240 on /dev/input/event1)
[38092.854182] mipi_dsi_panel_power ili9487 reset
[38093.134102] mipi_hx8357_lcd_on start       [38093.284159] mipi_hx8357_lcd_on end
       panel: screen off after 60 s idle      (again, nobody touched it)
```

The kernel log is the evidence, not the panel's own sentence: `lcd_off` costs 160 ms and `lcd_on` costs 430 ms
including the `ili9487` reset. And at rest the glass holds one image: two reads of `/dev/fb0` eight seconds apart hash
the same (`84812a841653b196…`), where `docs/12-diana-on-the-glass.md` § 12.3's read-back of the old panel found two
frames seconds apart hashing *differently*. The same observation, inverted, is now the sign that the panel is idle
rather than working.

Host gates for both commits: `scripts/check-fast` → 0 failed, 5 skipped; `lucina-glass` 69 tests; `lucina-app-glass`
23 + 19 + 18.

**Counted again at serial 19, and one figure above does not reconcile.** `lucina-app-glass` is now **32 unit + 23 in
`tests/panel.rs` + 18**, and `lucina-glass` is still **69** (`docs/18-the-average-was-the-bug.md` § 18.10). The unit
side adds up: 23 here, plus the four tests `docs/16` § 16.6 counts and the five this doc's § 15.1 attributes to
serial 17, is 32 — which says that `23 + 19 + 18` was one release stale already when `docs/16` printed it. The panel
side does not: that file grew by six tests in this step and lands on 23, which would have put it at **17**, not the
19 named in `docs/14` § 14.2 and repeated here. Either 19 was wrong by two tests, or two tests in `tests/panel.rs`
were replaced rather than added in the serials between; this repo cannot now tell which, so both figures stay where
they were published and the difference is named instead of edited away.

## 15.7 Not claimed

* **Motion is still the expensive part.** At rest the page costs 1.2–2.0 ms a frame; during the entrance and a drag,
  the dirty areas cover ~109,000 px — about 71 % of a page — and such a frame measured 25–45 ms, i.e. 13–17 fps while
  something moves. A clipped partial render still walks every shape on the page, so "less of the page written" does
  not mean "less of the page drawn". The next real lever is caching the static parts of the page as pixels and drawing
  only what moved, or a vsync wait if `FBIOWAITVERTICAL` turns out to exist. Neither is done.
* **Panning is not available, and nothing here replaces it.** `FBIOPAN_DISPLAY` returns `EINVAL` (§ 15.5), so the
  partial writes go into the visible page; no torn frame has been seen, and that is an observation, not a proof.
* **`/init` is not supervising the panel on this boot.** Its three tries ran out before this session (the last one
  ended `Terminated` in `/data/lucina/logs/panel.log`), so the panel currently stays up because of a supervisor
  started over SSH, which also has three tries and will not survive a reboot. Putting supervision back in `/init`
  means writing the `boot` partition again, which needs the owner's word naming that partition.
* **`lucina-sendkeys` has no source in this tree**, like `lucina-shell`, `lucina-tailnet` and `startim1-input`
  (`docs/11-data-the-only-thing-that-survives.md` § 11.3's correction about the shell binary covers the same gap). The
  taps above were injected with the deployed binary, whose accepted form is `touch:<x>,<y>` in **device pixels** on
  `--dev /dev/input/event1`; the digitiser is `event1 (ms-msg20xx), x 0..320 y 0..480`, and `event2` is the keypad,
  which is where an unqualified tap goes and why one silently did nothing.
* **The pager dots are small at 360 dp** and the `ProgressTrack` still reads as two disconnected bars. Both are shared
  concept widgets; changing them changes the desktop pages too, so they were left for a decision rather than quietly
  patched.
* **These are the handset's own reports, not a floor.** 1754/1800 idle frames and 1.22 ms a frame are what serial 15
  reported while it was live, on this one handset; no frame-rate guarantee and no comparison against another build is
  being claimed, and § 15.4's `fps` caveat applies to every rate quoted from a run where the glass went dark.
