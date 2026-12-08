# 20 — The second lamp and the 200 ms turn: a report on a clock, and a page turn made of copies (2026-12-06, 14:30 → 15:45)

The owner's two complaints, quoted as sent: **"It still lags, and the button backlight is still on with the screen
off."** Both are about the handset in the hand rather than about a screenshot, and they turned into three releases.
Nothing about them was committed as a numbered serial, so the artifacts date them instead: the string
`keyboard-backlight` is in the payload of the serial 20 bundle (built 14:35) and of the two after it; `ticks in the
window` — wording only a per-window report can produce — first appears in serial 21's bundle (14:52); `slide: +`, the
new line that prices the handset's own composition, only in serial 22's (15:15). The handset's own state file carries
the last step: `serial 22`, `version 2026.12.06-22`, `from 21`.

This document is the successor to `docs/18` and `docs/19`: those two left an idle and a drag path measured and a test
harness that refused to invent a number. What they could not see was the second lamp on the board, and what the
harness could not read was a report that arrived only when a tick happened to land on a multiple of 300.

## 20.1 The keypad lamp is a second PMIC channel, and standby wrote only the first

`crates/lucina-app-glass/src/screen.rs:98` records the reason the owner could see in a dark room: the panel's blanking
and the glass's own backlight were treated as one channel, and `keyboard-backlight` is another, so a standby that
reached the first left the digits glowing. `docs/16` found the lamp behind the glass and `docs/17` made it a setting,
and both of them were arguing about one of this handset's two channels without knowing there was a second — which is
worth stating because a battery drain and a lit room are the same bug viewed from two ends, and the repo had proved
only the end it happened to measure.

The fix is two more sysfs paths in the same struct — `keys` and `keys_max` (`screen.rs:113-114`) — written with the
same fraction of the node's own ceiling that the glass gets, and probed on its own (`screen.rs:143`) so that a handset
whose keypad LED is missing or unwritable costs nothing rather than failing the blank: the blank is the thing that
stops the drawing, so a knob that cannot be opened must not be allowed to lose it. `screen.rs:1067` is the invariant
the owner asked for, written as a test name and as an assertion — `standby_puts_the_keypad_lamp_out_with_the_panel_and_input_returns_it`
— and its content is that blanking the panel reaches neither lamp a second time: both go out together and both come
back together, one write per edge, which is the rule `docs/16` established for the first lamp now applied to the
second.

Proved on the glass, not in code, by the suite's standby case. Awake after a touch, `/sys/class/leds/lcd-backlight`
and `/sys/class/leds/keyboard-backlight` both read `255`; ninety seconds later, both read `0`. That is now one case —
*standby takes the glass and both lamps down with it* — rather than a thing someone has to remember to look at, and
the difference matters: a fix verified by a person who knows where to look is an anecdote, and a fix verified by a
case that fails on its own is a regression barrier.

## 20.2 A report block became a window, on a clock

`docs/19` § 19.4 left the panel printing a block every 300 frames it counted and dividing every figure by the panel's
uptime. Serial 21 changed both halves. A block now covers the seconds since the previous block, arrives every 5 s
while the glass is lit and every 60 s while it is dark (`REPORT_EVERY` and `DARK_REPORT_EVERY`,
`crates/lucina-app-glass/src/panel.rs:104`, `:107`), and it carries three counters that did not exist: `ticks` (loop
iterations), `dark` (iterations that found the glass powered down) and `drew` (iterations that put pixels on it).

What that buys is the sentence the standby case needed. A dark window on the handset reads

```
panel: screen off after 60 s idle
panel: 123 frames in 60.0 s (2.0 fps), screen notification
panel:   681 ticks in the window, 558 with the glass dark, 0 of the 123 frames drew
panel:   rasterized 0 px = 0 per frame = 0.0% of a whole page; copied 0 px; wrote 0 px to the glass
```

— 681 turns of the loop, 558 of them found the glass down and cost 100 ms of waiting each, and none of them
rasterized, copied or wrote a pixel. `frames` is the awake part of that 681: 123, the iterations taken before the
blank landed inside the same window. Before serial 21 this was not measurable at all — the blocks during a standby
did not arrive, because the frames they were gated on were exactly the frames a standby does not have. The reader in
`lucina-apptest` lost its subtraction along with the totals: `panel::reports` now returns one `Metrics` per block and
nothing is differenced. That is the point — a lifetime average and a window are different claims, and only one of
them can be asserted by a case that lasted 20 s.

Two things written in `docs/19` are superseded by that. § 19.4's rule *"a `panel` number is a window or it says it is
a lifetime average — two report blocks give a window; one does not"* described the subtraction the reader no longer
performs, and § 19.7's first bullet parked both numeric cases on the grounds that a block might not arrive inside a
case at all. With a 5 s lit interval one block *is* a window, so both cases are live: the standby case above and *a
run of page turns keeps a window and names its cost* now assert numbers on the handset instead of being skipped.

**And the trap this whole section exists to spring.** `frames` is a loop-tick count, so `fps` — `frames` divided by
seconds — has always been a tick rate, in this release and in every one before it. Every `fps` published in
`docs/14` through `docs/18` therefore includes the ticks that drew nothing: `docs/14` § 14.4's 27–29 fps is what a
fresh process animating almost every tick reports, and a panel that has been up an hour and spends most of its life
dark reports 8.4 from the same counter. `drew` is the only metric that can say *"no picture was made"* without also
saying *"the panel hung"*, which is precisely the ambiguity `docs/19` § 19.3's rule "absent is not zero" was written
to prevent and could not enforce while there was one counter. The A/B comparisons in those documents still hold — the
same instrument was on both sides of each one — but none of their headline figures was ever pictures a second, and a
reader who wants that claim has to ask for `drew`.

## 20.3 Where a page turn's milliseconds went, and what took them out

The owner's "it still lags" was measured before it was answered. On serial 21, a storm of page keys run by the suite
on the handset produced **4.1–4.6 fps**, **200.36–236.22 ms of drawing a frame**, worst frame **528.8 ms**. The fixes
in `docs/18` had taken the idle and the drag paths down; a *turn* had not moved, and the reason was in the composition
rather than in the pages. `Transition::compose`
(`crates/lucina-glass/src/screens/mod.rs:76-120`) puts both pages on the glass with `blit`, and `blit` costs 500–690 ns
per destination pixel whatever the caller wants: it runs `edge(sd_rrect(..))` and a bilinear `sample()` for every
pixel and has no `rad = 0` fast path (`crates/lucina-glass/src/canvas.rs:811-850` is the loop, and `:832` and `:846`
are the two calls). A turn therefore paid the signed-distance and resample price for two full pages, 153,600 px each,
every frame, to achieve a slide that is a horizontal displacement.

`stage.rs` now composes a turn on the handset with copies. `paste` (`crates/lucina-app-glass/src/stage.rs:350`, after
`crop`) moves a strip of one canvas into another of identical geometry with a `copy_from_slice` per row, honouring the
clip in both axes — a plate moved 1:1, sampled once per pixel and blended not at all. The moving branch of
`Stage::draw` (`stage.rs:131-133`) takes the leaving plate as its background with one whole-page paste, lays a flat
`fill_rrect` dim over it, and pastes the arriving page's own strip at its pixel offset.

What was given up is documented at the call (`stage.rs:128-129`): the zoom-out of the leaving page, its drift, the
shadow ahead of the edge, and the rounding of that edge. **155 ms of blits on a device that has 33 ms** is what this
passage used to charge those four decorations, and the attribution is wrong in the way this section is otherwise
careful about: the 155 ms comes from the paragraph above it — `blit` at 500–690 ns per destination pixel across
**two whole 153,600 px pages** — which is the price of the mechanism, not of what was dressed up on top of it. Since
`blit` has no `rad = 0` fast path, a flat slide drawn with `blit` pays the same milliseconds. Four decorations were
removed and the frame went 200.36–236.22 ms to 36.24–44.39; § 20.3's own sentence says "two more changes came with it",
so the drop is not single-variable and nothing in the record isolates the decorations' share of it — the paragraph
below prices two further changes made in the same commit. The judgement for
removing them stands on the frame budget rather than on that number: at four frames a second a hand cannot tell a
scaled, rounded, shadowed slide from a flat one, and at thirty it would not have to because the cost would not fit.

Two more changes came with it, both measured. The arriving page is drawn only across the columns the glass can show —
`push_clip` with `rad = 0`, which is a rectangle clip and carries no SDF cost (`stage.rs:115`). And the page being
*left* is rasterized once per move rather than once per frame, keyed on `t.start` and not on the wall clock
(`stage.rs:93-103`), because crossing a second in the middle of a 0.62 s turn would put a 36 ms raster inside a 33 ms
tick — which is the stutter and not the fix.

`--panel-slide` costs both compositions, and the table is the argument for the change (30 reps, host,
`lucina-app-glass --panel-slide 30`):

| part of one turn | core `compose` | the handset's copies |
|---|---|---|
| composition, whole page | 7.08 ms (46.1 ns/px) | 0.21 ms — 0.01 + 0.01 + 0.19 |
| leaving page | blit scaled 2.57 ms, unscaled 3.53 ms | paste of the baked plate 0.01 ms |
| arriving page | blit rounded 3.28 ms | paste of its strip 0.01 ms |
| dim | 0.13 ms | 0.19 ms |
| arriving page raster | 1.36 ms | 1.13 ms clipped to its strip |

On the handset the same change moved the storm case from 200–236 ms of drawing per frame to **36.24, 37.96 and
44.39 ms** at **22.2, 21.6 and 18.4 fps**, with 109–111 of 109–111 ticks drawing a whole page (151,559–153,600 px per
frame, 98.7–100 % of a page), the worst frame 110.8–165.7 ms instead of 528.8, and the write steady at 6.27–7.39 ms —
above the 5.56 ms a serial-18 drag wrote per frame (`docs/18` § 18.7) and far below serial 17's 13.66 ms. `drew`
equals `frames` equals `ticks` in
those windows, and that equality is the claim being made rather than a tautology: every turn of the loop in that
window put a page on the glass.

The floor that is left has a name and a measurement, and `--panel-parts` running *on the handset* is what names it.
Two runs of 40 reps, quoted from the second, agree within a tenth:

| primitive, over 4,806 px | ms | ns/px |
|---|---|---|
| `fill_rrect_soft` (a shadow) | 4.333 | **901.6** |
| `blit` (a glass or a picture) | 2.866 | **596.2** |
| whole-page copy, the backdrop | 1.945 | 404.6 |
| `arc` (the timer sweep) | 1.134 | 235.9 |
| `clear` (an opaque fill) | 0.662 | 137.8 |
| `fill_rrect` with alpha | 0.339 | 70.6 |
| `fill_rrect` opaque | 0.221 | 45.9 |

Read as areas rather than as primitives, the same instrument says where a page's 36–40 ms actually goes: on the
notification page `stack` costs 32.04 ms at 747.2 ns/px and `pager` 11.98 ms at 779.8 ns/px; on the agenda `grid`
costs 19.70 ms at 345.9 ns/px and `days` 8.41 ms at 505.6; on the build page `actions` 17.53 ms at 472.3 and `header`
12.02 ms at 161.2 for 74,560 px. And the little `clock`, 0.7 % of a page, costs 1.45 ms at **1,395 ns/px** — the most
expensive thing per pixel on the glass. Against the table above those are the shadow-and-blit numbers, not the fill
numbers: a settled area is being rasterized at the price of a soft shadow, which is the same finding `docs/18` § 18.3
made about blend tables, arriving at the level above it.

Clipping is not the remaining answer either: the arriving page's own raster, clipped to the strip it can show, is
36.49 ms of the 38.77 ms whole page — clipping a page that is a third on screen buys 6 %, because what costs is the
element work and not the pixels. So a turn is now ~46 ms of which ~39 ms is rasterizing the page that is arriving,
and the next order of magnitude is not another composition trick in `lucina-app-glass`. It is those areas paying fill
prices instead of SDF prices, which is `lucina-glass` work — the crate that holds `Canvas::fill_run`,
`paint_backdrop` and every screen named above, and where `docs/18` § 18.3's blend tables were fixed — and it is
named here rather than changed here, because changing it would put two lanes' raster work inside one release whose
claim is about a slide.

## 20.4 What the suite got wrong, and the handset caught

Running the rewritten glass suite on the phone found four defects, and the handset — not a host test — is what caught
each one. A fifth appeared only when the suite was run a *second* time, against the next binary (§ 20.5). All five are
ways for a green line to mean something other than what it says, which is the only class of bug a test suite is
obliged to hunt.

* **A `panel` step answered itself from before the case.** The standby case blanked the glass, proved both lamps at
  `0`, then asked for `dark >= 400` — and was handed the last *lit* window, written a minute earlier: 152 ticks, 0
  dark, 30.2 fps. The step waited only when the case's region held no block at all, and by then it held fifteen. So
  `CaseState` now carries a second mark, `panel_from` (`crates/lucina-apptest/src/exec.rs:35`), opened at the start of
  each non-`panel` step (`run.rs`, before `exec::run`), and the step reads the newest block closed *inside that
  window* (`exec::panel_tail`, `exec.rs:84`); if none has closed it waits, and if the wait runs out it fails saying
  that, rather than falling back to a stale block. Consecutive `panel` steps still share one window, so a case can
  check five metrics of one animation without paying five report intervals for them.
  `crates/lucina-apptest/tests/execute.rs:249`, `a_panel_step_waits_for_the_window_the_case_opened`, is the regression
  test, built from the exact lit-and-dark blocks quoted in § 20.2.
* **`frames` is not what reached the glass.** Two thresholds were written as `frames <= 10` and `frames >= 60`, and on
  a phone at rest `frames` equals `ticks` — 152 — so the first could never pass and the second proved nothing about
  painting. `docs/19` § 19.4 had already written that the `fps` headline is a tick rate, and the suite walked into its
  own version of the trap. The draw assertions now use `drew`, which is the only metric that can say "nothing
  happened" without also saying "the panel hung".
* **A settled page was read while it was still settling.** `wait 8` put the idle read inside the window that covers
  the wake and the card entrance — 137 ticks, 65 of them drew, 15.35 ms a frame — a true account of those seconds and
  the wrong thing to assert about rest. The case is now `wait 12` and named for what it measures: *a settled page
  holds its tick and repaints nothing*.
* **`--case` could not name a case.** The filter went through `push::safe`, the filename check, which refuses spaces —
  and every case name is a sentence, including the one `docs/19` § 19.6's own recipe selects. `push::safe_filter`
  (`crates/lucina-apptest/src/push.rs:68`) is the boundary for a quoted argument instead: no quote, no `$` or
  backtick, no newline; spaces allowed, because that is what a case name is made of. The recipe —
  `--case "exactly one panel"` — is what should have caught this and did not, because the command in the document had
  never been run: it failed at the filter check, not at the handset. A command printed in a document is a claim that
  nobody has executed until something executes it, and this defect is the reason `docs/19` § 19.6's recipe should now
  be re-run rather than trusted.
* **A case that passed only on an idle phone.** *a touch reaches the glass* asserted `screen on by input` after
  injecting a touch — but never darkened the glass first. Against serial 22 it passed because the handset had stood
  unused long enough between cases for standby to blank it; minutes later, started from a lit phone, the same case
  failed, because there was no wake to observe. The suite was green and the case was not a test. It now writes
  `screen-off 1` itself, proves the lamp at `255`, waits out the blank, proves `0`, and only then touches — 12 steps.
  **Four of the five defects were found by running the suite; the fifth was found by running it twice**, which is the
  only reason anyone learns that an assertion depends on the room.

What the suite says on the handset, with the first four defects fixed (serial 22):

| suite | result |
|---|---|
| `startim1-glass.suite` (12 cases) | 11 pass, 1 fail — 77 steps in 171 s; the failure was *a settled page holds its tick* reading the wake window |
| same case, re-run alone | `startim1-glass: 1 cases, 6 steps in 13 s -- 1 pass` (152 ticks, 1 drew, 746 px/frame, 0.17 ms write) |
| `TEMPLATE.suite` (10 cases) | 8 pass, 1 known-fail, 1 skip — 37 steps in 7 s |

And against serial 23, with the fifth case fix in place, the first fully green release run:

| suite | result |
|---|---|
| `startim1-glass.suite` (12 cases) | **12 pass, 0 fail, 0 skipped — 84 steps in 254 s** |

Three report windows out of that run are the numbers the release stands on:

| window | what the panel said |
|---|---|
| standby, 60 s dark | `151 frames of 700 ticks at 2.5 fps (549 dark)`, `0 px/frame`, `drew 0` |
| a run of page turns | `112 frames of 112 ticks at 22.3 fps`, `152408 px/frame (99.2% of a page)`, `36.3 ms drawing + 6.28 ms writing`, `85 of 112 that drew missed the deadline`, `worst 88.1 ms` |
| a settled page | `152 frames of 152 ticks at 30.2 fps`, `0 px/frame`, `drew 0`, `0 ms drawing + 0 ms writing` |

The last line is the one that closes a question the earlier releases left open: a page with nothing to repaint costs
the loop *nothing* — 152 ticks in five seconds, zero bytes to `/dev/fb0` — so the ceiling during a turn is the raster,
and not the loop hunting for work it does not need.

So the glass suite is green against serial 22 apart from the one case whose threshold was wrong, and that case passes
once it asks about rest instead of about the two seconds after a keypress — which is the difference between a failing
test and a badly-asked question, and the reason the re-run is published beside the failure rather than instead of it.
`TEMPLATE` still skips its `--binary` case and still parks the crash-loop case, which is the intended shape: the
template proves the harness, not the product.

## 20.5 The release, and what is installed

Serial 22 is on the handset: `/data/lucina/apps/lucina-app-glass`, 3,177,172 B,
`sha256:da7d7619d69455781fa85d03a75707a76ce8cb02551b698b45b4eadb8f80428c`, bundle
`sha256:de0d21c7c8ff9a9082429e28fa3efd3b41e4d7f7e8d26519a23bde0b480ddc90`, signed with the D-012 release key,
installed over the wire by `lucina-appupdate push --install`. No flash was written, and the previous binary is kept in
`/data/lucina/apps/previous` — subject to `docs/18` § 18.11's open bug about what `previous` holds after a repeated
install, which is why a rollback here is a plan and not a guarantee.

The three `--preview` digests are serial 21's, unchanged, and asserted as such by the suite. That identity is the
proof that matters most in this release and it is easy to skip: a page turn was rewritten from a resampled composite
to two copies and a fill, and the only claim anyone wants from that is *the pixels a settled page shows did not
change*. `docs/16` and `docs/17` used the same instrument for standby changes and `docs/18` for a rasterisation
change; here it is doing a different job, because a slide is the one thing a preview render cannot show — so what the
render certifies is that the fix stayed in the motion and never leaked into the picture, and the motion is certified
separately by the storm case in § 20.3.

**An hour later the handset runs serial 23**, and it is on the record because of what the install did rather than what
it changed. The change was one sentence: `screen-off` holding `0` — the never value — was logged as
`dark after 0 s idle`, which reads as instant black while the same number is described as `never dark` two functions
away. The fix is a branch, and it shipped as 3,177,064 B `sha256:36bc31970880fd2d1d8fe4a8c199205ae19f37885c6c5ec850f6b2247608e727`
(bundle `sha256:bd1082645a18c55cc07f63d0f57e4a3b100029749f699561e4dfcf0cff6ead70`, `serial 23 (from 22)`), verified on
the running phone: `echo 0 > /data/lucina/settings/screen-off` logs `panel: dark never`, `echo 1` logs
`panel: dark after 60 s idle`.

What the install exposed is the update system's real failure mode — **and it is not a new discovery, which is the
sharper version of the same sentence.** `docs/14` § 14.6 already recorded this exact state on this handset, nine
releases earlier: `restart lucina-app-glass pid 20355: no supervised try left, reboot to pick it up`, the three tries
spent by earlier installs, the panel started by hand under `setsid`. What serial 23 adds is that the state was reached
through the *supported* path — `push --install` returning success while saying the words out loud — and that the
documented recovery was not applied to the updater between the two events. It is worse than a bad bundle: a bundle that
fails verification is refused; a bundle that installs successfully on a boot with no supervised tries left *succeeds and
takes the screen away*, and cannot even be recovered by rebooting from here — `reboot` over the wire returns cleanly
and changes nothing, as `/proc/uptime` reading `58610.85` seconds afterwards proves. This time the updater said it
itself — `restart lucina-app-glass pid 5103: no supervised try left, reboot to pick it up` — and then left the handset
with no UI: no process, dark glass, the log ending at `update card -> #23, 1 files, waiting for the tap`.

The recovery is `init.sh`'s own line run by hand, and it is written down because it is the only one that works over
the wire:

```sh
setsid env LUCINA_FONT_DIR=/data/lucina/fonts /data/lucina/apps/lucina-app-glass --panel /dev/fb0 \
    >> /data/lucina/logs/panel.log 2>&1 < /dev/null &
```

`/bin/setsid` is what makes it survive the session — the same reason `docs/14` § 14.6 restarts a timed panel with
`setsid` rather than with `&`, and there is no `nohup` to reach for on this ramdisk. Started that way it came back as
pid 10650 — `first frame 579.19 ms after open`, then a 5 s window at 26.8 fps with 45 of 134 ticks drawing, both lamps
at 255. What is *not* proven by this release is the ordinary case: an install landing on a boot that still has its
three tries.

The trap itself has a fix in the tree and none on the phone. `crates/lucina-appupdate/src/restart.rs` now starts the
screen itself when no supervisor answers inside `SUPERVISOR_WAIT` (8 s against `init.sh`'s 3 s sleep, so the silence
is a real answer): `/bin/setsid`, the panel's own log for stdio, and the command line *and environment* read out of
`/proc` before the kill — `LUCINA_FONT_DIR` comes from `init.sh`, and a panel started without it paints a page with no
glyphs on it. It then believes `/proc` rather than the pid `setsid` returned, and reports
`the updater ran it and it is not in /proc, so it died on the way up` when the new process does not appear. Verified
as far as a host can: 55 lib and 18 integration tests, plus `/bin/setsid` on the ramdisk confirmed by a detached
process that outlived its ssh session. **Not installed**, because shipping it means replacing the program that
installs things: the armv7 binary is 1,129,164 B `sha256:73624691b5b5f024c0ed93fe90f906ad06c867ede0051295236cb40c785a2aa0`
and the handset still behaves exactly as described above. Until it ships, `previous/` plus a hand-started panel is the
rollback plan.

## 20.6 What this release corrects in the earlier documents

* **The board has a floating-point unit.** `/proc/cpuinfo` on the running Diana says
  `Processor : ARMv7 Processor rev 1 (v7l)`, `CPU part : 0xc05` — a Cortex-A5, which `docs/01-device.md` already
  records — and `Features : swp half thumb fastmult vfp edsp thumbee neon vfpv3`. So the explanation that first went
  with `docs/18` § 18.3's blend-table fix — written in the bring-up record as "on a Cortex-A5 with no FPU" — was wrong
  about the cause, and `docs/18` § 18.3 as published already says the opposite. **The measurement stands and the
  explanation does not**:
  the 22.4 → 2.7 ns/px on a 4,806 px rounded rect is the instrument's own output and bit-identical at both ends. What
  made 768 chained floating-point operations expensive was that they were rebuilt for every row of a run at most 89 px
  long, on one slow core, and that cost is the whole price of a translucent plate whether the multiply is hardware or
  not. It is worth saying plainly because the wrong reason points the next person at a software-float fix this board
  does not need.
* **"ARM76" is not this chip.** The name reached the bring-up record from the vendor's `arch_armv7_msm7x27` machine
  line rather than from the CPU, in five places, and it is wrong: ARM76 is an ARMv5-era in-order core with no NEON and
  no VFP, while MSM7627A's part `0xc05` is ARMv7. No document in this repo uses it — `docs/01-device.md` records the
  Cortex-A5 and reads `CPU id 410fc051` off the running kernel, whose part nibbles are the same `0xc05` — but the
  sentences that were written under that name ("the loop asks for 33 ms between frames and does not get it", "one
  process on one handset … on a single ARM76", "the 1.5 MB saving costs about 1.3 fps on the one ARM76 core") are true
  whatever the core is called, so no measurement in them changes. What has to change is anyone's plan to match a build
  to the name instead of to `/proc/cpuinfo`.
* **`fps` is a tick rate, and the earlier documents are left as published.** Stated in full in § 20.2, because it
  reaches back through `docs/14`, `docs/15`, `docs/16`, `docs/17` and `docs/18`: their frame counts include ticks that
  drew nothing, their serial-to-serial comparisons are still valid as comparisons, and `drew` is the counter that
  describes a picture. The same caution covers the figures in those files that this release did not touch — the
  per-frame averages that a windowed report would now print differently, the `480 dp` sentences that describe the
  value `DESIGN_W` held before serial 14 rather than the 360 it holds now, and the host test counts `docs/18` § 18.10
  already records as not reconciling. They are left as written, with this note pointing at them: a correction that
  silently rewrites the numbers it invalidates is not a correction, and the reader who wants the current instrument
  reads § 20.2 and runs § 20.4's suites.
* **Two of `docs/19`'s parked cases are un-parked**, and one of its rules (§ 19.4, two blocks make a window) no
  longer describes the reader. `docs/19` § 19.7's "no `panel` number is green on the handset yet" is now history, and
  § 20.4 is the account of what the numbers said when they arrived.
* **A premise that ran through the earlier releases is false.** `docs/15` § 15.7 and `docs/14` § 14.6 both treat a
  reboot as the thing that puts supervision back — the panel started over SSH "also has three tries and will not
  survive a reboot", which was written as a temporary cost, and `docs/14` asks the owner to name `boot` so a
  supervised re-launch can be exercised. Serial 23 showed that `reboot` on this handset returns cleanly and does not
  reboot (`/proc/uptime` `58610.85` s afterwards), so the hand-started panel is not a deviation to be washed out by
  the next restart; it is the standing state, and supervision across a real restart has never been observed on this
  installation. `docs/14` § 14.6 also recorded this release's install failure nine releases earlier, under the same
  words — which is the part of § 20.5 that a reader who has been here before should not have to discover twice.

## 20.7 Not claimed

* **One handset, one afternoon.** The suite's pass means the numbers held on this device on 2026-12-06, and it is now
  two runs of the same twelve cases — which is how the fifth defect in § 20.4 was found. No automated re-run per
  release exists yet; `docs/19` § 19.6's recipe is the manual path, and `/data` holds 43,548 KiB free against about
  104 MB of staged bundles that nobody has pruned — so the harness that measures the phone is itself filling it.
* **The green run is on a panel that a person started.** Serial 23 reached the glass through § 20.5's hand-run
  `setsid` line, not through `/init`, so what those twelve cases prove is the binary and the loop, not the boot. The
  case named *exactly one panel is running* is the guard that keeps that honest: it fails if a second copy is drawing
  underneath, and it passes only for `/data/lucina/apps/lucina-app-glass`.
* **No frame is proven to have reached the panel.** There is still no vsync to time against (`docs/14` § 14.1) and
  the kernel's `fb0/blank` reads empty (`docs/15` § 15.1), so every figure here remains the app's own account of the
  work it did and not of what the glass showed. `worst 110.8–165.7 ms` is the worst *measured draw*, and the first
  frame of a turn is the one that also bakes the page being left — `docs/18` § 18.12's warning about reading `worst`
  as smoothness applies to it unchanged.
* **The turn is faster, not smooth.** 18.4–22.2 fps against a 30 fps deadline is a visible improvement over 4.6, and
  it is still missing two ticks in three. § 20.2's "fps is a tick rate" caveat applies to these figures exactly as it
  applied to the old ones; what is new is that `drew` now lets a reader check it.
* **`--panel-parts` is a host-shaped instrument on a phone.** It prices primitives inside one process on the handset,
  which is the closest thing to a profiler this board offers, but it is not the panel loop and its numbers are not the
  frames a hand sees. § 20.3's per-area table is an argument about where to work next, not a frame-rate measurement.
* **The four decorations were removed, not made cheap — and the 155 ms belongs to `blit`, not to them.** The handset's
  slide has no zoom-out, no drift, no
  leading shadow and no rounded edge; the core's `compose` still draws all four and is what the gallery and the host
  render, so the two are now visibly different artefacts by design, and this document records which one a phone gets.
  What § 20.3 corrects is the price tag: 155 ms is `blit` across two whole pages, which a flat slide would also have
  paid, so no measurement here says how much of it was the decorations.
