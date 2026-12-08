# 12 — Diana on the glass, and the six rules the digitiser taught us (2026-12-05 22:55 → 2026-12-06 04:35)

The panel work in `docs/08-wifi-and-panel.md` was a picture held on the glass by a shell loop. This is the other
thing: **Diana's own UI running as the handset's panel**, painting from the framebuffer and taking input from the
digitiser, and the six evdev facts it took to prove the input path on hardware rather than in a fixture.

The frame-rate side of the same work is `docs/14-from-6-5-to-29-7-frames-per-second.md`; the install path that gets
a new panel binary onto the glass is `docs/13-an-app-update-system-that-never-writes-flash.md`.

## 12.1 No second UI was written

`lucina-app-glass --panel` takes the same `Stage` the gallery shows inside a window on the desktop boards and paints
it on `/dev/fb0` from the digitiser's own events. The screens, the tokens and the animations are the ones the phone
concept already has, and the layout crate is **unmodified in this change** — which is the point. The fit comes from
the density, not from editing the layout for this panel.

That was a correction. The first attempt put the desktop shell on the glass; the owner's answer was that Diana has
her own layout, and she does.

## 12.2 The density was chosen by looking at the pixels

The panel is 320 x 480 px of RGB565 (`docs/08-wifi-and-panel.md` § 8.1); the concept's page is 360 x 800 dp. The
panel is neither that width nor that height, so the only real decision is pixels per dp. `--preview <out.png>
[WxH] [screen] [design_w]` renders the same canvas the handset gets, on the host, and the three candidates were
looked at rather than reasoned about:

| dp across the 320 px | px per dp | page in dp | what it costs |
|---|---|---|---|
| 360 (the concept's own width) | 0.889 | 360 x 540 | the agenda's fourth week of tiles, and the notification's pager dots and actions, fall off the bottom |
| 533 | 0.601 | 533 x 800 | everything fits — it is the concept's own height — but a 17 dp day number is 10 px and the status bar is 8 px |
| **480 (taken)** | **0.667** | **480 x 720** | all three screens fit; a day number is 11 px, a 44 dp tap target is 29 px |

480 is the widest density at which nothing is clipped — the notification screen is the binding one, its pager dots
need 712 dp of page — and therefore the largest text available. Two thirds is also an exact ratio, which keeps the
pixel grid from drifting. `crates/lucina-app-glass/src/panel.rs` carries it as `DESIGN_W: f32 = 480.0`, and the
panel prints what it decided at open:

```
panel: msmfb30_80301 320x480 at 16 bpp -> canvas 320x480 px = 480x720 dp at 0.667 px/dp
panel: first frame 1454.811667 ms after open, screen build
panel: 300 frames in 37.0 s (8.1 fps)
```

Those are the boot-time figures from `docs/11` § 11.5, taken from `/data/lucina/logs/panel.log` rather than from a
terminal. An earlier manual run reported 598 ms to the first frame and 7.1 fps; its log went to tmpfs and did not
survive the reboot, so the reproducible numbers are these.

**Superseded on 2026-12-06 by serial 14, which is why the table above no longer describes the running handset:**
`DESIGN_W` is `360.0`, and the first line of every run is now
`panel: msmfb30_80301 320x480 at 16 bpp -> canvas 320x480 px = 360x540 dp at 0.889 px/dp`. 480 dp is a *large* window
class; the concept's own rule 13 has always said the Diana phone is 360 dp, compact, one column, and the panel was not
obeying it. The fit was won by removing elements from the phone pages, not by shrinking them — see
`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` §§ 15.2–15.3, which also gives the measured cost (28.80 ms →
1.22 ms of drawing a frame, 8.1 → 29.1 fps).

## 12.3 The host and the handset draw the same bytes

The strongest check here is not a screenshot. `--preview` runs the panel's own drawing code and writes a PNG without
touching `/dev/fb0`, so it was run **on the handset** (`LUCINA_FONT_DIR=/data/lucina/fonts`) and on the build host,
from the old installed binary, the size-optimised build and the release build. Nine files, three screens, every
render for a given screen byte-identical:

```
69affb4f6e94e4b9…  screen 0     dfeb222e25bd64df…  screen 1     b694eec9bea200f4…  screen 2
```

The last two are the host's own render hashes re-appearing exactly, which also says the fonts in `/data` and the
fonts on the host produce the same pixels. The armv7 build and the host build draw the same screen, so what was
reviewed on a laptop is what the glass gets. A `/dev/fb0` read-back (307,200 B, RGB565) decoded on the host shows
the Build screen as reviewed — 9:41, the LIVE pill, `Phase 2 of 3` at 76 %, Work / Talks, four actions, the sheet
mid-sweep — and two reads four seconds apart hash differently, which is the animation running rather than a stuck
frame.

## 12.4 What the digitiser actually is

The node is `event1`, named **`ms-msg20xx`**, and the bitmasks the panel reads back from it say everything:

| advertised | value | consequence |
|---|---|---|
| `EV` | **`9`** | `EV_SYN \| EV_ABS` only — no `EV_KEY`, so no `BTN_TOUCH` from this node |
| `ABS` | MT position X/Y, MT misc, `ABS_MT_TRACKING_ID (0x39)` | the contact protocol is multi-touch, not the legacy one |
| X / Y range | 0..320, 0..480 | device pixels, matching the panel |
| `ABS_MT_TRACKING_ID` range | 0..2 | up to three contacts |
| `ABS_MT_SLOT` | **absent** | the **slot-less** protocol: each contact is closed by `SYN_MT_REPORT` |
| `ABS_X` / `ABS_Y` | **absent** | no single-touch fallback to read |
| `BTN_TOUCH` | **absent** | nobody tells the stack when a finger lands; the frames say it |

And one struct fact that decides everything else: **`struct input_event` is 16 bytes on this kernel** (2.6.38 on
armv7 carries a 32-bit `timeval`) where the same Rust build on x86_64 says **24**. `crates/lucina-app/src/input.rs`
publishes it as `EVENT_BYTES`, and the panel prints it at open together with what the ioctls reported:

```
panel: evdev frame 16 bytes
panel: input event1 (ms-msg20xx): x 0..320 y 0..480 ranges true slotless-mt true
```

Those lines exist because a wrong stride is not a crash: it is a screen that ignores you, which looks exactly like a
driver problem.

## 12.5 The six rules, each measured

To test the touch path without a finger on the glass, the port ships `crates/lucina-app/src/bin/lucina-sendkeys.rs`:
`lucina-sendkeys [--dev /dev/input/eventN] [--gap ms] [--echo] <action>...` with `touch:X,Y`, `touchmove:X,Y`,
`touchup`, key presses and a `watch:` action. The route it takes is the one this image has — **no `sendevent` in the
busybox build, `/dev/uinput` present and unused**. What it learned is the part worth reading:

1. **`evdev_write` returns success whether or not anybody receives it.** A write into `/dev/input/event1` is accepted
   even when no client will ever see the record, so the return value proves only that the fd was open. The tool
   therefore opens the node `O_RDWR` and prints what a *reader* gets (`--echo`). That echo is the ground truth; the
   `Ok` was never evidence of anything.
2. **A frame consisting only of `EV_SYN` records reaches no client at all.** Four such writes returned `Ok`; none
   appeared in the echo. So a synthetic lift cannot be a bare `SYN_REPORT` — it has to be the `EV_ABS` this node
   advertises for exactly that purpose, `ABS_MT_TRACKING_ID (0x39) = -1`, followed by the syns, which is the release
   frame the vendor driver itself uses.
3. **An event type the node does not declare is accepted and dropped.** `event1` reports `EV=9`, so an injected
   `BTN_TOUCH` goes nowhere. The panel synthesises it in `MtFrames` from the frames instead — a press on the first
   frame carrying a contact, released when the contact goes, with the **position written before the button** so a
   press never arrives at the previous frame's coordinates.
4. **The kernel re-stamps what it accepts.** Records written with `tv = 0` came back through the reader at
   `tv_sec 14855`. Nothing about the timestamp is ours to control, so nothing in the framing may depend on it.
5. **A driver reports only the axis that moved, and the kernel holds the last value.** A contact may therefore
   arrive as `X` alone with the `Y` from an earlier frame — and so does an injection, for the same reason.
6. **The record stride must be 16 here.** Reading at 24 on the handset does not fail; it reads a stream of garbage at
   a slowly drifting offset, which is the most confusing possible failure because the node, the ranges and the
   ioctls all still look correct.

Three measurement traps produced two confident and wrong verdicts before rule 1 was found. `dd bs=16 count=40`
writes only whole blocks and discards its buffered tail when a timeout kills it, so a `dd`-driven injection appears
to deliver less than it did. `cat > file` is block-buffered to a file, so a capture taken that way shows the first
records late or not at all. And a blocked `evdev_read` re-checks its condition every 10 s, so a window in which
nothing arrives is indistinguishable from a window in which something was dropped.

## 12.6 The two real defects those rules exposed

Both were in the slot-less framing, and **neither was visible from any host test** — they only appeared once a real
event stream arrived on real hardware.

* **Positions had to be sticky across frames.** Requiring both axes inside one `SYN_MT_REPORT` lost every contact
  after the first, because of rule 5: the second tap arrived as one axis and was discarded as incomplete.
* **`tracking` was latching past its own frame.** A negative tracking id kept one frame too long reads as a finger
  that never left; `down` stays true, and **no further press is ever synthesised**. On the handset's serial 9 build
  that meant the very first tap worked — the card took it and installed the update — and every tap after that did
  nothing at all, on the very build that was supposed to fix it.

Fixed by resetting `tracking` at `SYN_REPORT` and by the sticky axes, pinned by
`slotless_mt_becomes_pointer_then_touch` (a single-axis contact keeps the last `Y`; a negative tracking id lifts) and
`a_lift_by_negative_tracking_id_does_not_outlive_its_frame` in `crates/lucina-app/src/input.rs`.

## 12.7 Device pixels, not dp — the contact that was never where you sent it

The panel's log speaks **dp**; `lucina-sendkeys touch:X,Y` takes **device pixels**. With k = 0.667 px/dp the
conversion is 2/3, and getting it wrong is not an error, it is a contact at the edge of the screen: a touch sent to
`240,642` — the update card's centre in dp — lands as `panel: touch down at 480,720 dp`, the ceiling of both axes,
and `panel: … card left it`. The card's centre in the units the tool wants is **160,428**. (**k is 0.889 since serial
14**, so this 2/3 conversion is the serial-13 build's, and the dp figures in the log below are its page — the rule
that the tool wants device pixels is unchanged, `docs/15` § 15.2.)

With that straight, the tap that installed `docs/13`'s serial 13, logged by the panel with `--raw` (per-record
tracing, off by default) so the reader can see both the records and what the framing made of them:

```
panel: evdev frame 16 bytes
panel: input event1 (ms-msg20xx): x 0..320 y 0..480 ranges true slotless-mt true
panel: raw event1 type 3 code 53 value 160
panel: raw event1 type 3 code 54 value 428
panel: raw event1 type 0 code 2 value 0
panel: raw event1 type 0 code 0 value 0
panel: touch down at 240,642 dp, card took it
panel: raw event1 type 3 code 57 value -1
panel: raw event1 type 0 code 0 value 0
panel: touch up at 240,642 dp, dx +0 dp
```

`type 3 code 53/54` is `EV_ABS`/`ABS_MT_POSITION_X`/`_Y` at **160,428** — device pixels, correctly converted to the
240,642 dp the panel reports; `code 2` is `SYN_MT_REPORT`, `code 0` is `SYN_REPORT`, and `code 57`
(`ABS_MT_TRACKING_ID`) with value `-1` is the lift of rule 2. Three contacts in a row each log a press and a lift,
which is the behaviour the latched `tracking` made impossible.

The same framing turns the page, which is what turns the framebuffer of `docs/08-wifi-and-panel.md` into an
interface: `panel: touch up at 60,360 dp, dx -360 dp` followed by `panel: swipe -360 dp -> agenda`. Paging by touch
works in both directions.

## 12.8 Not proven

* **The keypad has never been used by a hand on the glass, and has been driven on it by a suite.** `7x27a_kp` —
  MENU / BACK / SEARCH / HOME on `event2`/`event3` —
  is handled in code and unit-tested on the host, and when this line was written no such key had been pressed against
  the panel on the handset. That changed with `startim1-glass.suite`, which injects `key:102`, `key:139`, `key:158` and
  `key:217` on the handset and asserts what the panel reports back (`docs/19` § 19.5). Two things made that harder than
  expected, both in `docs/26` § 26.2: **the input topology was wrong in these pages** — `event2`
  carries the keypad, `event3` the volume pair, `event6` the power key, and the kernel silently drops an injected code
  that the node it is written to does not claim in its `B:` mask, so a step writing KEY_POWER to `event2` "passed" while
  the device ignored it — and every keypad result since is a byte written to the vendor node by a test tool. No human
  finger has pressed one of these keys against this UI.
* **The `--raw` trace is a debugging view, not a measurement.** Its output is stderr, stderr is unbuffered, and the
  loop has 13 ms to a frame; with the flag off the same build measured 25.8 then 26.8 fps over the
  following frames, unchanged from `docs/14`'s steady state. With it on, the writes are inside the frame budget.
* **What is proven here is the injected path.** Every contact quoted was written into `/dev/input/event1` and read
  back from the same node. A finger drives the same driver and produces the same records, but the panel's response to
  a real finger was not separately measured, and the swipe is proven with injections in both directions.
