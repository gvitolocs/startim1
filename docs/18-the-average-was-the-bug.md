# 18 — The average was the bug: a benchmark, a histogram, and the three costs under a finger (2026-12-06, 12:00 → 13:00)

The owner's sentence, quoted as sent: **"also animations are laging benchmark them"**. The report was true — a drag
and a page turn did stutter — and the instruction was not "guess why", it was *benchmark it*. That turned out to be
the harder ask, because the panel's report up to this morning could not answer it. Every run in `docs/14` and
`docs/15` printed averages: **`33.14 ms of drawing per frame`** (`docs/14-from-6-5-to-29-7-frames-per-second.md`
§ 14.3), and `docs/15` § 15.4's whole table is a column of them. An average conceals a tail. A run that idles for 39
frames and then spends 40 ms on the 40th prints a healthy number while the glass visibly stutters, and there was
nothing in the old report that could tell those two runs apart.

So the instrument came first, the benchmark came second, and the three causes below arrived in the order the
distribution put them in. This shipped as **serial 18** and **serial 19** through
`docs/13-an-app-update-system-that-never-writes-flash.md`'s route — into `/data`, no partition written.

## 18.1 The instrument: a distribution, not a mean

`Stats` gained a seven-bucket frame-cost histogram — `FRAME_BUCKETS = [8, 16, 25, 33, 50, 100]` ms, which is the
`[0,8) [8,16) [16,25) [25,33) [33,50) [50,100) [100,∞)` set — plus `ms_worst` and `over`, the count of frames past
the 33.3 ms deadline that `pace()` runs the loop against (`docs/14` § 14.3). The sampling rule matters as much as the
buckets: `Composer::note_frame(ms, budget)` records **only frames that actually drew**, and deliberately **not**
`--verify` frames. The framebuffer readback `verify()` uses to prove a partial frame against a whole render is a
whole-page copy; sampling it would swamp the histogram with a cost that only exists when somebody is checking
correctness, and would masquerade as stutter on the run that was being honest.

The line, from the wiggle pass on serial 19:

```
panel:   411 frames that drew: 0 under 8 ms, 233 to 16, 48 to 25, 76 to 33, 32 to 50, 21 to 100, 1 over 100;
         worst 400.9 ms, 54 missed the 33.3 ms deadline
```

Everything a decision needs is in that line: the shape between the ends, how many frames are late, and whether the
lateness is by a whisker or by a whole frame. § 18.8 is a reading of the middle, and § 18.12 is a warning about
`worst`. The average did not go away — it is still the fastest way to see whether a step helped at all — but it
stopped being the only thing printed, and the table in § 18.7 could not have been written without that.

## 18.2 The benchmark: rest, wiggle, swipe

Three passes, run over ssh against the live panel, with the contacts written into `/dev/input/event1` — the digitiser
`docs/12` and `docs/15` identify, not the keypad on `event2`, where an unqualified contact silently does nothing:

```sh
lucina-sendkeys --dev /dev/input/event1 --gap 30
```

| pass | what it does | what it isolates |
| --- | --- | --- |
| **rest** | 15 s, untouched | the loop, the clock area, and the cost of nothing happening |
| **wiggle** | one press, then 380 `touchmove`s across the action row | pointer motion with **no page turn** — dirtiness and blending, with no transition in the way |
| **swipe** | 5 full-width swipes alternating direction, 18 s | the turn itself: plates that were never built, and a whole page moving at once |

`--screen-off 0` on every run, so standby never dims a measurement. That is `docs/15` § 15.4's first caveat applied
instead of merely recorded: a run whose glass went dark divides lit frames by the whole wall clock and reports a rate
the panel never ran at.

## 18.3 Cause one: the blend tables were rebuilt for every row of every plate

`Canvas::fill_run` computed its blend table before it blended a row: `((s - d) * alpha + d).round()` for all 256
entries, for each of the three channels — **768 float operations, to lay down a run at most 89 px long**. On this
~600 MHz core that is not a setup cost beside the work; it *is* the cost of a translucent plate.

A `LutMemo` keyed on `(colour, alpha.to_bits())` and alive for one `fill_rrect` builds each table once per plate
instead of once per row. An alpha rounded-rect fill went from **22.4 ns/px to 2.7 ns/px** (host-measured, a 4,806 px
box), and the output is **bit-identical** — the memo holds the same values the loop computed, and the rounding rule
was not touched. What was *not* the cause belongs on the record, because the obvious story is the wrong one: this
repo's own device page says the core has a floating-point unit — `docs/01-device.md` reads `CPU id 410fc051`, NEON and
VFPv3 — so this is not software floating point being slow. It is 768 operations computed to blend a row that needs at
most 89, repeated for every row of every plate. The saving, and the identical output, are the same either way.

## 18.4 Cause two: dirtiness followed the finger across the whole page

An event anywhere on the digitiser armed **every** `OnEvent` area in the table. Moving a pointer 40 px repainted the
74,560 px header — 48.5 % of the page — because the header was registered as reacting to events, not as reacting to
that region. The `Tick` had no way to say the difference; it carried one timestamp for "something happened".

`Tick` now carries `pointer: Option<(f32,f32)>` beside a separate `gesture_at`. An area arms when the finger is
**inside its own box**; a genuine gesture — a press, a lift, a key page move, the things that can legitimately change
anything anywhere — still reaches the whole page, because it can. A drag frame went from **72.9 % of the page to
56.4 %** (§ 18.7, serial 17 to serial 18). The 56 % that is left is honest work: the action row and the animation the
finger drives really do move.

## 18.5 Cause three: a frame costs the bytes it moves, not the pixels it touches

This one was found by being wrong first, and the wrongness is the finding — though the numbers this section carried for
it were from a run whose report is no longer kept. It used to read: serial 18 cut a drag from 112,115 px a frame to
84,512 — 25 % fewer pixels — and the frame went 32.91 ms to 28.42 ms, "**a quarter of the pixels bought a tenth of the
time**". Those four figures appear nowhere else in this repository; the report line they came from is gone, and the
table in § 18.7 — same handset, same script, the same two serials, measured with the instrument this document exists to
introduce — gives **111,967 → 86,676 px (−23 %) against 56.07 → 18.66 ms of drawing (−67 %)**. The first two numbers are
within a rounding of § 18.4's, the time is not: the surviving session says the opposite of a tenth, and the stronger
thing besides.

So the conclusion holds and the arithmetic underneath it changed. Twenty-three percent of a pixel count cannot pay for
sixty-seven percent of a frame's time under any per-pixel price, which is the point cause three was making: what a
frame costs is the **number of passes made over its pixels**, not a count of them. A plate pays § 18.3's 768 float
operations per row of at most 89 px whether the plate moved four columns or four hundred, so shrinking the dirty area
removes whole passes and not merely a fraction of a raster — and that is why a modest cut in pixels moved the frame so
much more than proportionally.

What is **not** measured here is a single-variable test, and this section should not be read as having one. The closest
the record comes to a control is serial 18 → serial 19, which changed the path while leaving the pixels where they
were: 86,676 → 85,951 px, and the **average did not move** (18.66 → 18.05 ms) while the tail and the write did (147 of
412 late → 54 of 411, 5.56 → 3.75 ms of writing). That is what fixing memory traffic looks like — the worst frames and
the bytes to the framebuffer, not the mean — and it is the honest form of the claim. The mechanism is the one read out
of the code: the whole-page backdrop copy, the rects lifted back into the canvas, and `write()` doing
`comp.rows(*r).to_vec()` — a fresh allocation and another 338 KB copied — before a single pixel was handed to the
framebuffer. Serial 19 therefore changed the path rather than the count:

* `clear()` became **clip-aware**: it clears what is about to be drawn instead of the page.
* `Canvas::paint_backdrop()` copies **only the clip**, where the old code did a `px.copy_from_slice` of all 153,600 px.
* `rows()` already returns `&[u32]`, and is now passed as the slice it is rather than copied into a `Vec` on the way
  into `write()`.

Writing a drag across the three serials: **13.66 → 5.56 → 3.75 ms**. The first step is serial 18's smaller areas
moving fewer bytes; the second is this serial's copy that stopped happening. The drawing side barely moved from 18 to
19 (18.66 → 18.05 ms), which is the honest reading: § 18.3 and § 18.4 had already taken what the raster had to give,
and this step was about bytes.

## 18.6 The test that makes the clip a promise rather than a comment

A clip that is only an argument is a wish. In `tests/panel.rs`, for each area box in the table, the page is rendered
twice — once clipped to that box, once whole — and three things are required: inside the box the two renders are
**equal**; the rows **above** the box still carry a sentinel colour that nothing in the render was allowed to touch;
and the same below it.

The sentinel half is the half that matters, and it is the half that was broken invisibly for three serials. An
unbounded plate copy wrote outside the box and no evidence of it survived anywhere: the composer lifts **only the
box** into the framebuffer, so the pixels beyond it were never shipped, never read back, never compared, and never in
a preview render. The bug produced no artefact on the glass, no mismatch in `verify()`, and no different hash, across
three releases in which the code was measured, hashed and installed. It is caught by asserting about the part of the
canvas the device never looks at — which is the only place a clip can be proved.

## 18.7 The clean A/B

Same handset at uptime ~47,000 s (warm, not freshly booted), same script, and **exactly one panel process at a
time** — the condition § 18.9 is about. Serial 17 and serial 18 were still sitting in
`/data/lucina/update/staged/` on the handset, so nothing was rebuilt or reflashed to produce this table; each serial
came back from its staged bundle and was measured again.

That route is closed, and a reader should know it before trying to check this table: `/data` was pruned since, and
`docs/25` § 25.1 measures what a rebuild yields instead of the artifact — **serials 17 and 18 are unrecoverable as
bytes**. Every serial-17 and serial-18 cell below is therefore a one-time record of binaries that no longer exist
anywhere, with no digest published for them, not a run that can be repeated. The serial-19 column is the one that can:
its payload survives in `update/staged/19` and its glass is `c78ce50c…`, the digest `docs/25` rebuilds to this day.
`exactly one panel at a time` and `--screen-off 0` were the practice of these runs and are not fields in the lines
printed above — which is the gap § 19.4 was written to close, and today `startim1-glass.suite` asserts both
(`only`/`alive` in a case of its own, and a `dark` count beside every rate a `panel` step reports).

| pass | metric | serial 17 | serial 18 | serial 19 |
| --- | --- | --- | --- | --- |
| rest | fps | 28.7 | 28.7 | 29.1 |
| | drawing / writing ms | 3.53 / 0.61 | 3.41 / 0.65 | 3.50 / 0.47 |
| | frames that drew, missed 33.3 ms deadline | no report | 39 of 39 | 8 of 46 |
| wiggle | fps | 13.0 | 27.5 | 27.4 |
| | px per frame (% of page) | 111,967 (72.9 %) | 86,676 (56.4 %) | 85,951 (56.0 %) |
| | drawing / writing ms | 56.07 / 13.66 | 18.66 / 5.56 | 18.05 / 3.75 |
| | missed deadline | no report | 147 of 412 | 54 of 411 |
| swipe | fps | 13.3 | 20.0 | 22.3 |
| | px per frame (% of page) | 49,969 (32.5 %) | 68,362 (44.5 %) | 72,306 (47.1 %) |
| | drawing / writing ms | 47.77 / 5.20 | 29.80 / 4.40 | 27.09 / 2.92 |
| | missed deadline | no report | 213 of 213 | 136 of 253 |

`no report` is serial 17's honest cell, not a lost number: the histogram of § 18.1 does not exist in that binary. It
is the reason the claim in § 18.8 — that the gain of this step is in the tail — could not have been made from a
serial-17 report at all, and the rest row shows it most cleanly: 3.41 ms of drawing a frame against 3.50, i.e. no
change by the average, while the frames that cost something go from **39 of 39 late** to **8 of 46**. Two serials that
print the same mean and behave differently is exactly the case the old report could not see.

## 18.8 Two readings the table forces

* **The improvement is in the tail, not in the mean.** Serial 18 and serial 19 are the same drag by frame rate —
  27.5 against 27.4 — and a different drag by the thing a finger reports: the missed-deadline count goes **147 of 412
  → 54 of 411**, and 233 of those frames now finish inside 16 ms where they were spread over the 16–25 band. If this
  step had been judged on fps it would have been judged a nothing.
* **A page turn in serial 19 draws *more* of the page per frame than serial 17 did, at twice the rate**: 47.1 %
  against 32.5 %, 22.3 fps against 13.3. That single row is the lesson of the whole step. Pixel count was never the
  quantity to minimise; fewer and cheaper passes over more pixels beat more and costlier passes over fewer, and the
  only reason anyone believed otherwise here is that pixel count was the only second number the report printed.

## 18.9 A measurement that had to be thrown away, said out loud

The first run of this benchmark was invalid, and the cause was one character of shell quoting. Starting a binary
under test means stopping the panel that is running, and the `kill 17472 19081` that was meant to do it was typed
**outside** the `ssh '…'` quotes — it killed two host processes and left the handset's supervisor and its panel
running. Every number below came from **two panels on one core**, fighting for it:

| pass | the discarded draft | what it actually measured |
| --- | --- | --- |
| rest | 28.9 fps | a panel drawing underneath the panel being timed |
| wiggle | 21.7 fps, 201 deadline misses | the same, interleaved |
| swipe | 14.1 fps | the same |

None of it is in § 18.7, and it is published here as a correction rather than dropped, because a report that keeps
only its surviving numbers is not an instrument. Two rules came out of it, and both are in the script rather than in
an intention:

* a panel benchmark **prints the competing-process check in the same command as the run**, so "there was only one
  panel" is a line in the log rather than a belief held by the person reading it;
* the script **takes the binary and the log directory as arguments**, so an A/B cannot share a log directory by
  accident and mistake one serial's frames for another's.

## 18.10 Serials 18 and 19, and what proves that no pixel moved

| | serial 18 | serial 19 |
| --- | --- | --- |
| binary | 3,163,628 B `ed3b3367c4a35d6b…` | 3,164,196 B `c78ce50cb2aaef33…` |
| bundle | 3,164,456 B `fbd066de4030370a3df2cc24…` | 3,165,024 B `000bc08495e70df42285da30…` |
| version | `2026.12.06-18` | `2026.12.06-19` |

Serial 19 in full: binary
`c78ce50cb2aaef33679b5e0d6bc17739673b5b44134099c40023ab5459b3edd7`, bundle
`000bc08495e70df42285da30bcf7be6e660bf16502240f0752c8fe955c4541a4`. Both bundles are one member, signed with the
project release key `1917f5ee6197c1fd`, carry no `Kind::Partition` member, and were installed with
`lucina-appupdate push --ssh root@<handset> --install`. The armv7 binary hashed the same on the host and on the
handset.

The three `--preview` renders came back from the handset as `0ee74866cf20fecc…`, `9340e245d01e1b53…`,
`bff9d39ade5eb255…` — **identical to serials 14, 15, 16 and 17's**. This is the same proof `docs/16` and `docs/17`
used for a different kind of change, and here it matters more: a blend-table memo, a new dirtiness rule and a clipped
plate copy must move **no pixel**, only what it costs to put them there. That is exactly the class of change a
screenshot cannot check and a wrong clip could silently wreck. Nothing outside `/data` was written.

Host gates at serial 19: `lucina-app-glass` **32 unit + 23 in `tests/panel.rs` + 18** in the other suite,
`lucina-glass` **69**. `tests/panel.rs` grew by six tests in this step, of which § 18.6's clip promise is the one
that outlives this doc. One discrepancy, stated rather than smoothed over: 23 minus the six added here is 17, and
`docs/14` § 14.2, `docs/15` § 15.6 and `docs/16` § 16.6 each record **19** for that file. Either the 19 was wrong by
two tests, or two of them were replaced rather than added in the serials between, and this doc cannot tell which from
here — so the older lines stand as those commits printed them, and the disagreement is written up in `docs/15` § 15.6.
The unit side, for what it is worth, reconciles exactly: 23 as counted at serials 14–15, plus the four tests serial 16
counts, plus the five serial 17 is recorded as adding in `screen.rs`, is 32.

## 18.11 One real bug found on the way, named here and closed in serial 25

Building that table meant installing three serials in a row. `push --install` reported two restarts and
`/data/lucina/update/state` says `from 18`, which is right. What is not right is the rollback:

```
rollback of lucina-app-glass: … hashes to c78ce50c…, the record says ed3b3367…
```

The file named there is `/data/lucina/apps/previous/lucina-app-glass`, and it holds serial **19**'s bytes. A repeated
install saved the new binary as the copy of the old one, so the file a rollback would put back is the file already on
the screen. The bug belonged to the installer's save-previous path, and it stayed open for two days as the paragraph
below; the closing paragraph of this section says how it was shut.

What worked here is the compare-before-write rule of `docs/13` § 13.2: `rollback` hashed the bytes it was about to
restore, found them disagreeing with the record, and refused. Had it trusted the filename, it would have "restored
serial 18" by installing serial 19, with no output to show for it. The consequence for anyone reading this repo is
narrow but real — after an install of a serial that was already installed, check the hash of `apps/previous/<app>`
against the record before calling a rollback a way back. The § 18.7 numbers do not depend on this: they came from the
staged bundles in `update/staged/`, not from the rollback path.

**Closed in serial 25** (2026-12-08, `docs/25-what-a-rebuild-is-not-and-a-rollback-that-read-its-own-source.md`
§§ 25.2–25.4), and the mechanism was two defects, not one: the source was chosen by directory instead of by hash, and
the pass that copies a file back wrote its own backup first, so a rollback reading `apps/previous` would have restored
the bytes it had just overwritten there. `rollback` now hashes both candidates and writes the sidecars before the
backup; `status` computes the claim it used to assert. Measured on the handset both ways: 25 → 24 → 25, `--check`
before each move, nothing written to flash.

## 18.12 Not claimed, and what is still slow

* **This is not 30 fps under a finger.** A drag averages 18.05 ms of drawing against a 33 ms budget, and **54 of 411
  drag frames plus 136 of 253 turn frames still miss the deadline**. The stutter got smaller. It is not gone.
* **`worst` is not smoothness, and a report line cannot say which kind of frame it is.** What has an artifact behind
  it: § 18.2's line is the only `worst` this document publishes from those runs — `worst 400.9 ms` from a wiggle pass
  on serial 19 — and `first frame … ms after open` is a line the panel prints on every boot, 579.545 ms in
  `docs/15`, 579.19 ms in `docs/20`, 575.96 ms in the handset's log today. What was inferred from those and never
  separated: that the ~400 ms *is* that first paint. The units differ — `worst` is the top of a draw-cost
  distribution, the other is wall clock from `open()` — and § 18.7's three passes run against one long-lived panel, so
  a first paint can only land in the first pass; a worst frame in a `rest` pass cannot be it. Also retracted here: the
  **"swipe pass's 515–1382 ms outliers are a page turn to a screen whose plates were never built"**. No report in this
  repository carries 515 or 1382 — the swipe rows above print fps, px/frame, drawing+writing ms and missed deadlines,
  and no `worst` — and the pass table at § 18.2 *defines* the swipe pass as exercising screens whose plates were never
  built, so quoting that pass's slowest frame as the evidence for that cause was circular reasoning wearing a number.
  Reading `worst` as a stutter figure is still wrong. What it costs is now measured with a control instead: a turn's
  opening tick is 385–408 ms entering a page that has a backdrop and 56 ms entering one that does not
  (`docs/21` § 21.4), which is why the bake moved to an idle tick (§ 21.8, on the glass: 46–48 ms), and a `panel` step
  in the test suite prints the window's `dark` count beside every rate so a quiet screen cannot be quoted as a frame
  rate.
* **The next steps are named, not done.** A transition cache holding the leaving screen's pixels, and building a
  screen's plates before the slide starts, are what the swipe histogram points at. Neither is written.
* **The 22.4 → 2.7 ns/px figure is a host measurement** (the 4,806 px box of § 18.3). The handset's numbers are the
  frame times in § 18.7, and the host core is not this core.
* **One handset, one warm session, no floor.** Uptime ~47,000 s, one script, one panel at a time: the table compares
  three serials under these conditions and is not a frame-rate guarantee. The `rest` pass reported 46 drawing frames
  out of a 15 s run, so its small cells are small.
* **There is still no vsync** (`docs/14` § 14.1, `docs/15` § 15.5, and `FBIOPAN_DISPLAY` = `EINVAL`), so "smooth" in
  this doc means *frames that finish before the next one is asked for*, against the loop's own 33 ms tick — not
  frames presented at a refresh the panel would report.
* **The installer bug of § 18.11 is fixed, in serial 25** (`docs/25-what-a-rebuild-is-not-and-a-rollback-that-read-its-own-source.md`
  § 25.3), and § 18.11 understated it: the rollback had a second defect behind the first, invisible because the first
  always refused before reaching it. `rollback` now chooses its source by hashing both `apps/previous` and the staged
  copy of the target serial, parks the restored bytes in their `.new` sidecar before taking the backup, and
  `rollback --check` proves a target without writing. So the sentence above is no longer a warning about a repeated
  install, and `docs/13`'s "the rollback is the previous bytes kept beside each app" is now verified by the tool that
  states it rather than by the design that intended it — with one caveat worth keeping: the *payloads* of serials 17
  and 18 are gone and cannot be rebuilt byte-for-byte, so a restorable release is only as durable as the copy under
  `update/staged/`.
