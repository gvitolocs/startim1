# 21 — An inventory of motion: every animated element priced, and the 400 ms tick that opens a turn (2026-12-06, 16:10 → 17:00)

The owner's sentence, quoted as sent: **"Inventory all the animation and visual elements and benchmark them. some of
them are fluid and smooth some still need work."** It is a request for a split, and `docs/14`–`docs/20` could not
produce one. Those documents can say a settled page rasterizes in 36–44 ms, and they can say a storm of page turns runs
18.4–22.2 fps, but neither figure names a *thing on the screen*: not the day chip that stretches, not the card thrown off
the stack, not the pill a dot grows into. Without that, the next optimization would have been chosen by taste, and on a
board with one 33 ms budget per frame, taste is how you spend a week making the wrong element faster.

So `lucina-app-glass --panel-anims [reps]` exists
(`crates/lucina-app-glass/src/panel.rs`, `anims()` at line 1392). It runs **twelve animated elements across the handset's
three pages through the panel's own `Composer::frame`**, each fired by the gesture that really moves it, and prints a
verdict per element. Two full runs on the handset, from one verified artifact, agree within about 15%.

## 21.1 What it measures, and the four things it refuses

An element is a page, an area from that page's `areas()` table, and a `Gesture` (`panel.rs:1178`):

* `Verb` / `Verbs` — a core action word, fired exactly as the on-handset suite fires it from a key
  (`select-thu`, `next-phase`, `page-4`, `replay`);
* `Press` / `Tap` — a real down/up pair at the area's own centre;
* `Drag` — five `Pointer::Move` events and a release, because a finger pull is decided by
  `Notification::pointer`'s `Up` velocity, not by a verb that imitates one.

Everything else is the loop's own code path: the same `Stage::phone(0.0)`, the same
`Composer::new(320, 480, 0.889)`, and a `Tick` built by `tick_of` (`panel.rs:1300`), which is a deliberate copy of the
literal the panel assembles at `panel.rs:575` rather than a shared helper — if the loop's `Tick` grows a field, this
instrument has to be told on purpose. The clock advances by `TICK`, so a `motion::LONG` move of 0.62 s spans the same
nineteen ticks here that it spends on the glass. That the raster is bit-identical between host and handset is the
`--preview` result from `docs/20` § 20.3, and it is what makes a host figure worth publishing about a phone.

Four refusals, because a benchmark that lies is worse than no benchmark:

1. **No framebuffer, and the run prints that itself.** The 6.47–7.39 ms the panel spends writing the glass is absent from
   every number below, so the first line of output states that "the drawing budget a frame really has is nearer 26 ms".
2. **An element that stopped answering its gesture is an error, not a row.** `fire` (`panel.rs:1327`) fails with
   *the page refused its gesture at x,y dp* instead of printing small numbers that would read as a fast element.
   `every_animated_element_still_answers_its_gesture` (`crates/lucina-app-glass/src/main.rs:480`) runs it under
   `cargo test`, because a test suite never notices on its own that an area was renamed or a widget stopped taking a touch.
3. **The measurement window closes at the *last* event.** A drag that starts at `at` and releases 0.36 s later has to be
   timed through the release. The first cut ended the window at `at`, and so priced the settle instead of the gesture;
   correcting that moved three of the twelve lines.
4. **The update card is staged, never pressed.** `card` (`panel.rs:1670`) writes the golden `pending` fixture under a
   temp root and times the band, but never calls `card.pointer`: in `Installing` that runs a real install
   (`crates/lucina-app-glass/src/update.rs:169`), and an instrument that costs frames has no business writing a
   partition. Its output line carries the word `staged` so nobody mistakes it for a live one.

## 21.2 The inventory

`box` is the area's share of the 320×480 glass; `drew` is the ticks in that element's own window that put pixels on it;
`late` is ticks whose draw passed 33 ms. All millisecond figures are **per tick**, and on the turn rows `late` counts
both replays — 28/19 means 28 late ticks of the 38 measured across two moves.

| page | element (gesture) | box | drew | mean | worst | late | verdict |
|---|---|---|---|---|---|---|---|
| build | header entrance — card up, 76% counts, track fills | 48.5% | 122/122 | 28.99 | 62.60 | 7 | needs work, barely |
| build | phase advance — the dot grows into a pill | 48.5% | 124/136 | 26.28 | 66.40 | 9 | needs work, barely |
| build | action press + release — the button springs back | 24.2% | 124/126 | 32.74 | 67.05 | 30 | needs work |
| agenda | day chip — the red pill stretches across | 10.8% | 122/122 | 40.63 | 77.04 | 118 | **does not fit** — 13.0 fps |
| agenda | a finger lands on a chip (the grid follows) | 10.8% | 124/126 | 39.07 | 111.32 | 118 | **does not fit** — 9.0 fps |
| agenda | calendar stagger + 51% count-up | 37.1% | 122/122 | 40.77 | 75.57 | 119 | **does not fit** — 13.2 fps |
| agenda | agenda header entrance | 23.1% | 122/122 | 42.13 | 101.11 | 117 | **does not fit** — 9.9 fps |
| notif | the title rises in | 20.8% | 122/122 | 46.97 | 101.77 | 122 | **does not fit** — 9.8 fps |
| notif | swipe — top card thrown, the rest move up | 27.9% | 122/122 | 45.50 | 90.69 | 120 | **does not fit** — 11.0 fps |
| notif | a finger drags the card across the glass | 27.9% | 144/144 | 46.33 | 92.55 | 143 | **does not fit** — 10.8 fps |
| notif | pager — width passes from dot to dot | 10.0% | 122/122 | 52.16 | 102.00 | 122 | **does not fit** — 9.8 fps |
| notif | action press + release | 21.2% | 124/126 | 46.17 | 101.87 | 124 | **does not fit** — 9.8 fps |
| — | **turn build → agenda** | whole page | — | 68.33 | **407.97** | 28/19 | § 21.4 |
| — | **turn notif → agenda** | whole page | — | 63.11 | **384.56** | 26/19 | § 21.4 |
| — | **turn build → notif** | whole page | — | 44.28 | 95.18 | 31/19 | **no 400 ms tick** |
| — | wake — first frame of a process | whole page | — | 380.9 cold | 28.29 warm | — | one-time, cacheable |
| — | update card, `pending` band (staged) | 372×152 dp | 122/138 | 50.83 | 111.66 | 122 | **does not fit** — 9.8 fps |

The split the owner asked for is the left-hand column: **the build page's three elements are the fluid ones, and nothing
on agenda or notification fits a frame.** The rest of this document is why, and it turns out to be two different reasons —
one that is a single cached operation, and one that is structural.

## 21.3 The floor holds: at rest, nothing repaints

The same run prints three at-rest lines — *build: 2 of 3 frames drew nothing at all, the one that settled cost 35.53 ms*
(agenda 40.79, notification 46.86) — and every one of the twelve elements reports
`tail: 16 of 16 ticks past the window drew nothing`. Sixteen ticks after the gesture ends, the invalidation model finds
nothing to draw, on the slow pages exactly as much as on the fast ones. `--panel-parts` adds the structural half of the
same statement: on all three pages, *the areas that never rest: 0 px = 0.0% of the page* — no area on this handset is
`Live::EveryFrame`, and every one of them goes still.

The live panel says it about a minute rather than a second: `603 ticks in the window, 597 with the glass dark, 0 of the 6
frames drew, 0.00 ms`. So standby, the dirty-region hashing and the settled page are finished work. Whatever still lags
is lag **in motion**, and only there — which is the reason the nine failing rows above are worth more than another
average.

## 21.4 The 385–408 ms tick that opens a turn, and the third turn that proves it

`turns` (`panel.rs:1569`) replays three page moves and prints the milliseconds tick by tick:

```
build -> agenda   408 12 18 25 30 30 37 43 43 46 48 54 58 63 67 68 69 71 60   (2597 ms of wall clock)
notif -> agenda   385 12 17 22 26 30 32 36 42 43 48 53 58 63 67 68 68 70 60   (2398 ms)
build -> notif     56 12 24 30 36 39 40 41 43 92 95 77 70 47 48 48 47 48 38   (1683 ms)
```

Both turns that arrive at **agenda** open with a 385–408 ms tick. The turn that arrives at **notification** opens with
56 ms. That is not a trend to average away, it is a controlled difference inside one run, and it maps exactly onto the
code: `agenda.rs:225` and `build.rs:271` call `Backdrop::ensure(&mut self.bg, cv, …)` while `notification.rs:238` sets
`backdrop: None`. `ensure` (`crates/lucina-glass/src/screens/mod.rs:48`) makes the photograph *and its blurred copy* —
`image.blurred((glass::BLUR * cv.k / 3.0).round())`, radius 5, three box passes each way — once per canvas size, and the
blur had never been priced before this run:

| operation | ms | ns/px |
|---|---|---|
| `blurred` (whole page, r=5) | **259.384** | **1688.7** |
| `fill_rrect_soft` (shadow) | 4.145 | 862.4 |
| `scrim` (2-stop, no corners) | 3.051 | 634.8 |
| `blit` (glass, picture) | 2.800 | 582.5 |
| whole page copy (backdrop) | 1.755 | 365.2 |
| `arc` (timer sweep) | 1.140 | 237.1 |
| `glass` (backdrop + rim) | 0.763 | 158.8 |
| `clear` (opaque fill) | 0.643 | 133.8 |
| text, 17 glyphs | 0.453 | 94.3 |
| `paint_backdrop` (whole page) | 1.868 | 12.2 |

259.384 ms is **6.7× the cost of rasterizing an entire page** (36–44 ms), at 1688.7 ns/px against the 236–290 a page
averages — the most expensive single operation ever measured on this board. And the thing it exists to serve, `glass`,
which composites that field under a card with its rim, is the second cheapest line on the list. So the cost is not the
frosted card. It is the field the frost reads, baked **inside the first frame of a move the hand has already made**.

Two independent confirmations came out of the same artifact. The wake line says the first frame a process makes is
**380.9 ms** and the same frame one tick later is **28.29 ms** — thirteen times — and nothing changes between them except
that a backdrop now exists. And `docs/18` § 18.12 had already noticed the shape of it without the cause: *"the ~400 ms
frame in every pass is the first paint building the blurred backdrop"*, and *"the swipe outliers of 515–1382 ms are a
turn to a screen whose plates were never built."* This run names the plate and prices it.

**The ramp is a different problem.** After the bake, a turn's ticks climb 12 → 71 ms across the move. While
`stage.moving` is `Some`, `regions()` takes the structural full pass (`crates/lucina-app-glass/src/regions.rs:494`) and
both pages are live, so a turn tick is the sum of two pages' areas as the arriving page slides into view — 0→1 ends at
71 ms where one settled page is 36–44. A page turn is therefore nineteen ticks, 26–28 of which miss the deadline:
**about 7 fps spread over 2.5 s of wall clock for a 0.62 s animation.** That does not contradict `docs/20`'s
18.4–22.2 fps; those windows mostly hold repeat frames of *one* animating page, which is what a storm of keys produces,
while this counts a single move from the tick the finger left the glass.

## 21.5 A frame in motion is a whole page

The most useful line in § 21.2 is a comparison that fails to hold up. The notification page's `title` area costs
**1.252 ms** in the static breakdown, and its entrance costs **46.97 ms** a tick. The agenda `days` chip costs
**8.089 ms** statically and **39.07 ms** a tap. An area whose own pixels cost one millisecond cannot be the reason a tick
costs forty-seven. Meanwhile the *whole* notification page rasterizes in 38.706 ms — within 8 ms of every animated tick
on that page — and the areas' own sums come out **above** the page on all three pages:

| page | whole page | sum of its areas |
|---|---|---|
| build | 36.343 ms | 37.152 ms |
| agenda | 44.490 ms | 43.942 ms |
| notification | 38.706 ms | 43.679 ms |

The reading, stated as the inference it is: when a page changes or a gesture arms it, a frame is effectively **a whole
page plus the composer's own move-composite**, and the clipped-rect machinery contributes nothing precisely when there is
motion — which is the only moment it was built to help. The build page's ticks (26.28–32.74 ms) sitting *below* its own
page raster (36.343) shows the partial pass does work there; on agenda and notification what gets armed is the page, not
the chip.

This inverts the conclusion a reader of `docs/20` might have drawn. The lever is not more precision about *which* rect to
redraw; it is fewer and cheaper operations inside whatever rect is chosen. Three operations appear in every failing area
and none of them is a fill: **`fill_rrect_soft` at 862.4 ns/px, `scrim` at 634.8 and a photograph `blit` at 582.5**,
against 133.8 for an opaque fill and 158.8 for `glass`. The owner's earlier instruction — *"put less elements but
bigger"* — arrives at the same place from the opposite direction, but sharpened: what costs on this core is not the count
of elements, it is the count of **soft edges drawn over photographs**.

## 21.6 The fix order the numbers give

1. **Move the bake out of the frame.** Build a page's `Backdrop` when the move is *requested* — in `go()` / `act`, or on
   any idle tick before it; a settled page has 33 ms free sixteen times a second and uses none of it. This deletes the
   largest single frame in this entire document (385–408 ms) from every turn into agenda and from every cold wake, with
   no new mathematics.
2. **Make the blur cheaper**, since it is 1688.7 ns/px. `glass::BLUR` is 16 dp; a field that soft cannot be judged at
   half resolution, so blur 160×240 and blit up. And one reusable row/column buffer would replace the 960 `Vec<u32>`
   allocations a single blur makes (`crates/lucina-glass/src/canvas.rs:865` allocates a fresh column vector for every
   column of every pass) on a board with 165 MB and no page-cache warmth to absorb it.
3. **Then attack the animated tick itself**, which is a page. With 1 and 2 done, agenda and notification still cost a
   whole page a tick: that needs the soft-edge and photo-blit count inside the armed areas reduced, or those areas made
   genuinely smaller — `360x262` header, `360x200` grid, `360x150` stack are the numbers to aim at.
4. **A live per-element case still cannot be written.** `docs/20` § 20.4's gap is unchanged: the panel reports on a wall
   clock, so `panel ${log}` cannot be aimed at one gesture, and `--panel-anims` is a host-path instrument, not a device
   measurement. The on-handset suite keeps its two floors, and this inventory says they are the right two to hold —
   `drew >= 60` / `fps >= 12` / `draw_ms <= 60` across a storm, `drew <= 20` on a settled page — both of which passed on
   serial 23.

## 21.7 Not claimed

* **No framebuffer, no write.** Every mean above is 6.47–7.39 ms low against what the handset spends per frame, and the
  instrument prints that caveat rather than only documenting it.
* **No frame is proven to have reached the glass.** There is still no vsync to time against (`docs/14` § 14.1) and
  `/sys/class/graphics/fb0/blank` reads back empty, so these remain the app's own account of its work.
* **±15% is this instrument's resolution.** Run to run on the same artifact: build header entrance 29.51/57.30/13 late
  against 28.99/62.60/7; wake 378.9 cold / 27.57 warm against 380.9 / 28.29; the build at-rest frame 27.97 against 35.53
  ms; `turn build → notif` 42.51 mean against 44.28. One core, thermal and co-scheduled, yields ranges — so the *groups*
  (fits / nearly / does not) and the *ordering* of areas are the claim, and a 4 ms difference is not.
* **§ 21.4 attributes the 380 ms tick to the blur from three measured facts** — 259.384 ms for the call, the 13× cold/warm
  ratio, and the bake appearing in the two turns that enter a page with `Backdrop::ensure` and not in the one that enters
  a page without it — not from a profiler, because this board has none.
* **Nothing in § 21.6 is implemented.** Items 1–2 live in `lucina-glass`, which is a different lane's crate; this
  document is the measurement that a future release should be judged against, and it describes serial 23's binary plus a
  host-only instrument.
* The at-rest evidence is the handset's own log and the sixteen-tick idle tails. `every_demo_runs` still reports 2 of 8
  host demos painting a minute after they end (`docs/19` § 19.2), so that test is not part of § 21.3's claim.
