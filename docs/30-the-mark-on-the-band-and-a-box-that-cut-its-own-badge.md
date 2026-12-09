# 30 — The mark on the band, and the box that was cutting its own badge (2026-12-09, 07:10 → 08:33)

`docs/28` § 28.8 closed with a list of things airplane mode did not have, and the first line was a prediction about
where a fix would have to live: *"A status-bar glyph … it is a `screen.rs` change and not a panel one."* That sentence
was the defect this project keeps being told about — a claim about a cause with no measurement behind it — and it was
wrong in both halves. The glyph turned out to be entirely the panel's own work, and the reason it had never been drawn
was not the idle rules but a missing rectangle in an invalidation table. Building it also turned up a second thing: the
unread badge on the same band has been drawn **cut in half** by its own box since the day it shipped, and nothing in the
114 panel tests that ran before this change could see it because none of them ever set the number.

Serials **41** (the mark) and **42** (the badge's box). Nothing here writes flash.

## 30.1 Why the band and not the tile

The tile shows the countdown, and the tile exists only while the power menu is up. So the sentence "this phone is off
the air for another ninety seconds" is currently written on a sheet that a finger summoned and that the same finger
closes — and a phone in a pocket says it nowhere. `docs/28` § 28.6's suite proved the deadline works; it did not prove
the state is *readable*, which is the difference between a control that cannot strand the handset and a control a human
can use.

The band is the one place on this glass that is visible with nothing open, and it already carries three marks — the
clock, the charge, and the unread dot — so the question was never whether the panel could draw a fourth. It was which
box would own it.

## 30.2 The slot is measured, not chosen

The band is 46 dp of a 360 dp page, and it is not empty. Rendered on the build host from the tree, with no clock, no
charge, no unread and no mark set, the columns that hold any ink at all (channel-sum > 300) are:

| dp | what is there |
|---|---|
| 27..54 | `chrome::status_bar`'s literal `"9:41"` (`crates/lucina-glass/src/widgets/chrome.rs:16`) |
| 268..285 | the four signal bars (`chrome.rs:33-36`: `right - 70 + i * 4.6`) |
| 290..306 | the Wi-Fi arcs and their dot (`chrome.rs:24-31`) |
| 314..339 | the chrome battery outline (`chrome.rs:19`) |

`"9:41"` is a lie on a phone, which is why `stage::paint_clock` overwrites it at 22..80; the chrome battery at 313..337
is overwritten by `stage::paint_charge`, which draws the real cell and the real percent. That leaves the middle of the
band — and the panel's own digits end at 262 — so **180..214 dp** is the stretch that holds nothing but background on
all three pages. Not deduced from the table: `the_band_shows_the_airplane_mark_it_is_given` renders each of the three
pages with the mark off and counts the lit pixels in the slot, and the count is **0 on each**, then asserts that with
the mark on, nothing outside the box changed — again on each of the three.

The box is `dp(180.0, 13.0, 34.0, 20.0, "airplane", Live::Airplane)` (`crates/lucina-app-glass/src/regions.rs`), which
at `K = 320/360` becomes pixels `(160, 11, 191, 30)`: 31 × 19. The glyph measures 20 × 12 inside that, 65 lit pixels,
origin at (165, 15).

## 30.3 The box keys on a boolean, because the alternative is 120 free repaints

The obvious design is a countdown in the band: *"✈ 87"*. It is wrong, and the reason is a number. `docs/21` certified
that a resting page draws and writes **nothing** — that is the whole basis on which this panel holds its frame rate on
a 116 MHz core. A band box keyed on the seconds would repaint on every one of `RESTORE_AFTER = 120` ticks of every
airplane window, on a glass that is otherwise certified still, to change two digits nobody is looking at because the
phone is in a pocket.

So `Live::Airplane` mixes `Tick::airplane`, and `airplane` is `stage.airplane() as u64` — the boolean *"is there a
mark"* — not the seconds (`crates/lucina-app-glass/src/panel.rs:982`). `the_airplane_edge_turns_the_airplane_box_and_nothing_else`
drives the whole window to prove what that buys: one draw at the cut, then `for k in 0..radio::RESTORE_AFTER` frames in
which the tile's own number moves every single frame and `comp.draws[airplane]` does **not move at all**, and the
pixels in the box are identical frame to frame, then one draw at the give-back, then the box back to its bare pixels.
The countdown stays where it belongs: on the tile, on the sheet, drawn only while the sheet is up.

## 30.4 One door, so the tile and the band cannot disagree

`Stage::sync_radio` is called with the same `radio::left(now)` the panel uses to decide whether to give the radio back,
and it sets the mark *before* its own `Sheet::Power` early return (`crates/lucina-app-glass/src/stage.rs:730`) — the
sheet is where the countdown lives, the band is where the fact lives, and the fact has to be recorded even on a frame
that returns early because no sheet is up. There is no second writer of `stage.airplane`, so a tile that says
`back in 120 s` and a band that says nothing are not two states that can drift; they are one read.

The log line is keyed on the same edge: `panel.rs:1358` writes `panel: the band marks the radio down` when the boolean
flips true and `panel: the band clears the mark` when it flips false. Those two sentences are what the handset suite
asserts, and they are the panel's own words, not the suite's.

## 30.5 The glyph, and what it is drawn with

`paint_airplane` (`crates/lucina-app-glass/src/stage.rs:1053`) is ten points mirrored about the box centre into a
19-point polygon, filled `color::SIGNAL` — no new asset, no font, no second lane's file. `Canvas::polygon` blends by
coverage (`crates/lucina-glass/src/canvas.rs:668-671`), so the wingtips have partly-lit edge pixels; that is why the
tests below assert *where* pixels changed rather than *how many*, and it is the reason an earlier draft of this file's
own test failed: I had written `changed == lit`, which is true only for a hard-edged fill.

`--preview` gained an `airplane` face, which sets the mark and draws the power sheet with the countdown armed, into a
canvas, never `/dev/fb0` — so the suite can render the shipped binary's pixels beside a live panel without fighting it
for the glass. Made on the build host at 07:44Z, on the handset against serial 41 at 07:50Z, and on the handset again
against serial 42 at 08:12Z, that render is **30,028 B with sha256
`830e60d68bfe8aa2c3921f18839449c4fff55502de7501d280173cbe186f0553`** all three times. Two things follow from one
digest: the glyph the invalidation model is keyed on is the glyph the device draws, font rasterisation included, and
the serial-42 table change moved **no pixels at all** — which is exactly what a fix to *when* a box repaints should
look like.

## 30.6 The defect the new test found in the box next door

Adding a band mark meant writing a test that says *"the pixels this mark changes are inside its box"*. That sentence is
true of the airplane mark. It is **not** true of the unread badge, and the test that proved it was the one I wrote for a
different element:

- `paint_unread` centres its dot at 274 dp with a 5 dp radius and right-aligns the count at 306 dp. Measured by
  bounding box over counts 1, 7, 12 and 140: the mark spans dp **269..306 × 18..29.2**, and 95 of its pixels sit
  outside the rectangle `regions.rs` tracked for it.
- That rectangle was `dp(278, 16, 16, 16)` — 277.9..294.8, i.e. **16 dp wide for a 37 dp mark**.
- The consequence is not a ghost, which is what I expected and what the first draft of the test asserted. Driving it
  through `Composer` says otherwise: on the frame a count *arrives*, the retained page and a whole-page render disagree
  on **110 pixels**. A dirty box renders the page clipped to itself and lifts only its own rectangle, so everything of
  the badge outside 278..294 never reaches the glass. The badge is drawn **cut off** — a chord instead of a dot, and
  digits sliced at the right edge — until some structural frame (boot, a page turn, the minute) redraws the whole page
  and it briefly looks right. On the frame the count *clears*, the mismatch is 0, which is why nothing ever caught it.
- The reason 114 tests missed it is in one field: not one of them ever set `Tick::notes` to a non-zero value — and
  114 is the count `cargo test -p lucina-app-glass --test panel` gave before the three tests in this file landed, 117
  after. The invariant `partial_frames_are_the_whole_page` is strong; it was simply never being run against this input.

Fixed by making the box the mark's measured extent: `dp(266.0, 12.0, 46.0, 24.0, "notify", Live::Notify)` in all three
tables. The cost is honest and small — a badge event now repaints 42 × 22 px where it used to repaint 15 × 15, on an
event that happens when a card lands. `the_unread_mark_fits_the_box_that_tracks_it` keeps it: it asserts the box spans
269..306, drives 0 → 3 → 0 through the composer, and requires `verify == 0` on **both** frames.

What this does **not** fix, stated because the measurement shows it: the badge's own coordinates sit on top of the
chrome signal bars (268..285) and the Wi-Fi arcs (290..306). The band is out of room, and moving the badge is a layout
decision with a pixel cost of its own, so it is recorded as a gap rather than changed under a commit about something
else.

## 30.7 The suite, and what the handset answered

`startim1-radio.suite` grew a third case, *the band marks the cut, outside the menu that made it* — 24 steps now, and the
ones that matter are: wake, hold the power key, press the Airplane tile, `file …/operstate equals down`, then the two
band words in the panel's own log, then `rm -f` the PNG, render it with the **installed** binary's `--preview`,
`file … exists`, and `file … sha256 830e60d6…`. The delete is load-bearing: a render that silently failed and left
yesterday's picture on the disk would pass a digest pin, which is the shape `docs/29` § 29.6 met with a segfaulting
`diff`.

Three runs, all read out of the phone's own report file rather than off the stream (`docs/19` § 19.6), over the cable
because case 1 takes `wlan0` down:

| release | steps | result | report |
|---|---|---|---|
| serial 41 | 82 | **3 cases, 82 steps in 183 s — 3 pass**, `rc` = `0` | 7,685 B, `f36964261a99b5845fddd21bd7249dd3f501ecc7630d58623e8805605d40cc24`, 07:52:41Z → 07:55:44Z |
| serial 42, the same steps | 82 | **3 cases, 82 steps in 184 s — 1 pass, 2 FAIL**, `rc` = `1` | 8,047 B, `a67d644e6a72d5b66629e204db837c227f4c581c367639e8bee810268822118c`, 08:13:06Z → 08:16:14Z |
| serial 42, the steps corrected | 85 | **3 cases, 85 steps in 201 s — 3 pass**, `rc` = `0`, no FAIL line | 7,675 B, `b47ca1562b3b55a46029133e4cda86ba9abea901a4b1dd4b4f81be76d29a215d`, 08:29:36Z → 08:32:59Z |

The middle row is the one worth reading, and it failed for a reason that was in the file and not in the phone. The two
messages were:

```
  FAIL log /data/lucina/logs/panel.log contains the kernel says up, default via  … nothing since this case started holds `the kernel says up, default via`
  FAIL file /sys/class/net/wlan0/operstate equals up  /sys/class/net/wlan0/operstate says `dormant`, the suite says `up`
```

What the panel had actually written at the give-back the first needle was hunting for:

```
panel: radio given back by the Airplane tile: the kernel still says dormant after wlan0 was given back, default via <gateway> is back
```

`radio::apply` (`crates/lucina-app-glass/src/radio.rs:214-243`) runs `/bin/busybox ip link set wlan0 up`, reads
`/sys/class/net/wlan0/operstate` **once**, and reports the word it got. There is no settle wait and no retry. On this
handset association takes longer than that single read, so the word is a race: across the four give-backs of the 08:13Z
run the panel read `dormant` three times and `up` once (`panel.log` lines 40271, 40422, 40469 against 40499), where the
four give-backs of the 07:52Z run — same steps, thirteen minutes earlier, a binary whose only difference is an
invalidation rectangle — all read `up` (lines 39785, 39942, 39983, 40013). Meanwhile the feature worked every time in
both runs: the sentence ends `default via <gateway> is back`, `ip route` agreed two steps later, the band cleared its
mark, and case 1's last two steps are still a packet to `1.1.1.1` and `1 packets received` back.

So the gate was quoting the fastest of three readings. That is the same defect `docs/29` § 29.4 spends a paragraph on
from the other side — *a field that reports what the program last believed is not a wire* — and here it was my own file,
asserting about my own control. Three changes, all in the suite:

- The needle is now two clauses, `default via` **and** `is back`, which survive whichever word the kernel had at that
  instant. `default via` alone will not do: a *refused* `ip route add default via` names the same words in its own
  complaint (`radio.rs:307-311`), so `is back` — which only the success branch at `radio.rs:313` writes — is what
  separates the claim from the failure it is meant to exclude.
- Each post-give-back `operstate` check waits six seconds, so it reads the settled link. Measured: at +4 s the node
  still said `dormant` in case 3 of the 08:13Z run, and said `up` at +4 s in case 1 of the same run.
- The second `log` needle in case 1 is **gone**, and that is the interesting one. `Step::Log` scans from the *case*
  start (`crates/lucina-apptest/src/exec.rs:66-69`), so the tile's give-back had already written `default via … is
  back` into the window the deadline half was about to assert on. Keeping the clause there would have produced a green
  step proving the first event and being read as proof about the second — the claim surviving on evidence from the wrong
  minute. What binds the route to the deadline now is the table around it: `out-not default via` asserted with the radio
  down, then the 130 s with nobody touching the glass, then the panel's `radio given back by its own deadline`, then
  `out default via`.

What this does **not** fix, stated because it is a shipped behaviour and a reader of the log pays for it: on a give-back
where the single read lands early, `panel.log` carries `the kernel still says dormant after wlan0 was given back` about
a phone that is coming back fine. `apply` returning that as its `Err` arm costs nothing today — `move_radio` logs it and
commits the deadline either way — but the sentence is scarier than the truth, and bounding it is a change to
`radio::apply`, which is on the open list rather than smuggled into a commit about a rectangle.

Cases are 42, 24 and 19. The handset was left as it was found: `operstate` up, `default via <gateway> dev wlan0`
present, the mark absent from `/run/lucina`, `screen-off` back to `1`.

One more number, because it is how the 08:25Z run got reported. It was started without `--report`, so the runner
mirrored nothing: no `startim1-radio.report`, no `.rc`, only the shell redirect I had aimed at a file of my own. It
printed `3 cases, 85 steps in 201 s — 3 pass`, and I read that off the redirect, and none of it is citable — the
convention in `docs/19` § 19.6 exists because a transcript in the wrong place is exactly as durable as the session that
made it. The row above is the re-run with the flag, at 08:29:36Z.

The file's two digests moved **together** when the needles moved, and then only one of them moved again: the run started
from 16,405 B at `0635fab5f2dfcc6f84e61cf256375bd8b347bcadc76d2b1482089c230b90707e` with steps digest
`eab1758319b1f4bee4e3fb04d53a016b125a590cb3b3845b1085623cd432a1f4`, both identical on the handset and on the build host
before 08:29:36Z. The header prose was written up afterwards — the six runs, the `dormant` counts, the missing
`--report` — which makes the file as published 18,626 B at
`611c0b3bb499cb480935251e665d5e8c55f30654d5dfe92f5800f26da43bf7a4`, **again identical at both ends and again with
`eab17583…` unmoved**. That is the two-digest rule made concrete: prose moves one and the measurement stands; a needle
moves the other, and every number above it has to be re-earned. The 82-step pair — `6fe8da13…` for the file,
`1b221ff3…` for the steps — belongs to the first two rows.


## 30.8 What is installed, and what is not proved

`lucina-app-glass` 3,410,660 B sha256 `0ffa68826f24c1f33f68db307cc6c5aa5652967fac1356cc2832b25f4f0f1c51`, in
`diana-42.star1` (3,411,488 B, sha256 `aaad5354c94f6d7f0c7d42df3bdce85642d716dcd2ddff611547642fb0ecf833`, key
`1917f5ee6197c1fd`), installed 08:12:13Z from serial 41 (`e560a9ea…`, `diana-41.star1` `c1beb5e3…`). Proven the way
`docs/22` requires: one panel process, `/proc/2321/exe` → `/data/lucina/apps/lucina-app-glass`, `/proc/2321/fd/1` →
`/data/lucina/logs/panel.log`, and the installed file hashing to the member the record signed.

Host gates for the same tree: `cargo test -p lucina-app-glass` **117 + 96 + 18 passed, 0 failed**;
`cargo test -p lucina-apptest` 4 + 28 + 17 passed; `cargo fmt --check` clean.

Not proved, and not claimed:

- **The mark while the glass is dark.** `panel.rs:930` returns from the compose loop while the idle rule holds the
  panel down, so nothing is drawn — including this. The honest claim is *shown on wake*, and the suite's cases write
  `screen-off 0` at their top precisely so taps land on a lit glass. No step asserts a mark on dark glass, and there is
  no number for it.
- **The badge overlap.** Measured (30.6), not fixed.
- **`Live::Airplane` under a page turn.** The box is in all three tables and the pixel claim holds on all three, but
  the turn itself is `docs/20`'s mechanism, and no test here cuts the radio *during* a swipe.
- **Cellular.** Same as `docs/28`: on this handset the airplane tile means the Wi-Fi radio, because that is the only
  radio with a driver.
- **The suites that pin bytes still name serial 40.** `startim1-glass.suite` and `startim1-appupdate.suite` assert the
  installed binary against the release record, and `TEMPLATE.suite` deliberately keeps an old pin as a demonstration.
  The radio suite is green against 42; a full re-key and re-run of the other seven is owed, and this row says so
  rather than carrying forward the 40 numbers as if they were 42's.
