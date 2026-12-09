# 22 — Serial 24 on the glass: what an install has to prove, and the turn measured on the shipped build (2026-12-06, 20:15 → 20:35)

The owner's two words, **"merge deploy"**, authorised the install that `docs/21` § 21.8 had deliberately held back.
That section ended with "**Nothing was installed**", and it ended that way on purpose: a fix measured on a second
instance of the app is a fix measured on a build nobody is running.

Nothing here writes a NAND partition. The bundle carries one installer member and one state record,
`lucina-appupdate` refuses any bundle with a `Kind::Partition` member in `make`, `verify`, `check`, `stage` and
`install` alike before a byte is written, and everything lands under `/data/lucina` (`docs/13` § 13.1).

## 22.1 The bundle, and the guard that rejected its name

`make --serial 24 --version 2026.12.06-24 lucina-app-glass=<armv7 build>` produced 3,206,556 B,
sha256 `d008bc251f623f31c8141e2503760733817d969d69def977cfa28ff019fd4bca`, holding

```
lucina-app-glass  3205728  af0fd89a3950ee5e5e31566d043d5a16b0e1af86924a01368f5d163c58fb27b9
```

signed by the baked release key `1917f5ee6197c1fd` — verified with no `--keys` argument, so the signature came from the
key compiled into the binary and not from a supplied one.

One gate worth knowing before a release is named: **`push` refuses a bundle whose file name is longer than 23
characters**, because a bundle member name has to fit the record. `startim1-serial24.bundle` was rejected and
`s24-glassbake.bundle` was not. The digest covers the bytes, so the rename changed nothing about what ships.

## 22.2 The install, and the sentence that is still true on this handset

```
confirmed on the handset: d008bc251f62…
staged lucina-app-glass (3205728 bytes)
installed lucina-app-glass (3205728 bytes)
state: serial 24 (from 23), date 2026-12-06T20:16:54Z, pending marker removed
restart lucina-app-glass pid 10650: no supervised try left, reboot to pick it up
```

Four lines of success and then the dark glass. `docs/20` § 20.5 recorded exactly this at serial 23 and
`AGENTS.md` keeps the rule: `init.sh` gives the panel three tries **per boot**, a long-lived boot may already have
spent them, and `reboot` issued over the wire returns cleanly while `/proc/uptime` keeps counting from the same boot.
The fix that would have removed this line is in `restart.rs` in the repository — **it is not in the `lucina-appupdate`
binary on the handset**, because serial 24's bundle carried only the glass app. The updater on the phone still prints
the sentence above, so the post-install check is still a human one.

The remedy is the documented one, applied by hand — `init.sh`'s own command line, under `setsid`, with the font
directory the panel needs:

```sh
setsid env LUCINA_FONT_DIR=/data/lucina/fonts /data/lucina/apps/lucina-app-glass --panel /dev/fb0 \
    >> /data/lucina/logs/panel.log 2>&1 < /dev/null &
```

**An install is not live because the state file says so.** The state file records what is on `/data`, not what is
driving the glass.

## 22.3 Proving the running bytes are the installed bytes

Two independent proofs, because neither is enough alone.

*Identity:* `readlink /proc/2876/exe` → `/data/lucina/apps/lucina-app-glass`, with **no `(deleted)` suffix** — so the
running process was exec'd from the file the installer wrote, not from the retired inode it replaced. `pgrep` does not
exist on this image, which is why the walk is over `/proc/*/exe`.

*Behaviour:* only the new code prints these lines. What an earlier version of this sentence added — that "they came
from the supervisor's own process, not from a test instance" — is not supported by anything in § 22.2: the supervised
restart there **failed** (`no supervised try left`), the panel was then started by hand with the `setsid` line above,
and these three lines carry no pid of their own. So they are the running panel's output, and they are not evidence of
supervision — which is the point § 22.2 makes and this bullet must not undo:

```
panel: agenda pre-drawn on an idle tick in 758 ms: a turn into it no longer pays its backdrop inside the first frame
panel: notification pre-drawn on an idle tick in 93 ms: …
panel: every page has its field; the bake scratch is returned
```

758 ms rather than the 398 ms § 21.8 measured — **on the handset too**, which an earlier version of this sentence got
wrong by calling § 21.8 a host path: `docs/21:222` prints "On the handset:" above that table, and it is § 21.1–§ 21.5
that use the host-only instrument (§ 21.6's limits). So this is a near-doubling of the same call on the same class of
device, and the explanation offered here — the boot was contended, another lane was using the handset — is a
plausible circumstance rather than a measurement: no `/proc/stat` sample or task-state census was taken around either
run. What it rests on is the **shape**, which is unaffected by the multiplier: one still tick pays for the photograph,
and the page without a photograph pays 93 ms.

## 22.4 The turn, on the shipped build

Four and six page turns injected on `/dev/input/event2` — the keypad, not the digitiser, because `event1` claims no
`EV_KEY` bit and swallows a `key:` without an error (`docs/19` § 19.5) — read out of the panel's own next report
window:

| build | window | frames | drew | mean draw | worst frame | frames over 100 ms |
|---|---|---|---|---|---|---|
| serial 23 (`docs/20` § 20.5) | storm, 5 s | 111–123 | 111–123 | 36.24–44.39 ms | **125–162 ms**, plus 385–408 ms on a turn's first tick | yes |
| serial 24, live | 5 s, 4 turns | 141 | 70 | 14.76 ms | **54.5 ms** | **0** |
| serial 24, live | 5 s, 6 turns | 138 | 86 | — | **59.4 ms** | **0** |

The 385–408 ms opening tick is gone from the shipped build, which is the whole point of § 21.8's change: it was a
photograph being blurred inside the frame a finger was already watching.

And the at-rest floor did not move either, which is the other half of the claim — a fix that made a settled page
repaint would be a regression wearing a benchmark: *152 frames in 5.0 s (30.2 fps), 0 of the 152 drew, 0.00 ms of
drawing, 0 px rasterized*.

**The pixels did not move.** The suite's three certified previews — `home.png 0ee74866…`, `agenda.png 9340e245…`,
`build.png bff9d39a…`, all digested against serial 21 — passed unchanged on serial 24's binary, from `--preview`,
which needs no framebuffer and no clock. That is the claim "a bake fills a cache and changes nothing a person can see",
proved by digest rather than by argument, and it is why the pins were *not* re-certified in this release.

## 22.5 The suite, and the case that failed once

`startim1-glass.suite`, re-pinned to `af0fd89a…` (`size 3205728`, `out serial 24`) and carrying the two new cases from
§ 21.8:

* run 1: **14 cases, 91 steps in 262 s — 13 pass, 1 FAIL**
* run 2, ten minutes later: **14 cases, 91 steps in 262 s — 14 pass**
* the failing case alone, re-run on the same binary: **pass**

Both new cases passed on the first run: `a page at rest bakes the photograph the next turn needs` reads the two bake
lines with `file` — a boot-time line sits outside the byte marks a case takes for itself, which is why it cannot be a
`log` step — and `a turn's worst frame is no longer a photograph being blurred` measured `worst_ms 54.2` over four
injected turns. That case is quoted by the name it carried on serial 24, because it is the name the step line printed;
serial 42 renamed it `a tenth of a turn's frames still fit under the 100 ms bucket` when its gate stopped being a
maximum (`docs/31` §31.4, `docs/19` §19.5).

The failure was the *older* storm case, on one window: `ticks >= 100` when the newest window held 92 —
*92 frames of 92 ticks at 18.4 fps, 45.25 ms drawing + 7.03 ms writing, worst 237 ms*. Run again it reported 108 frames
of 108 ticks at 21.6 fps, 37.88 ms drawing + 6.3 ms writing, worst 121 ms, and alone 104 ticks at 39.48 ms with worst
106.5 ms. So the window was slow, not the build: `ticks >= 100` counts wall-clock turns inside whatever the panel
happens to be finishing, and a report window can land in the tail of the previous case's animation.

**The threshold stayed where it is.** Loosening a floor because one run dipped under it is how a real regression gets a
free pass; what belongs in the record is the set of runs, not a number that makes them agree. The reason is stated
here rather than delegated: the case needs a gesture-scoped window rather than a clock-scoped one, and this handset has
no vsync to time against (`docs/14` § 14.1), so no threshold makes this step mean "the turn was smooth" — only
`draw_ms` and `worst_ms` describe the frames themselves. An earlier version of this paragraph cited § 31.6 item 4 of
the private bring-up notes for that reasoning, which a reader of this repository cannot check. **The floor did move
eventually, and the record says why rather than hiding it:** when serial 30's build measured 89, 112, 97 and 115 ticks
on the same binary against `ticks >= 100`, the floor was not merely inconvenient, it contradicted the same case's own
`fps >= 12` step (a five-second lit window makes 100 ticks a 20 fps floor, and 18.4–22.2 fps is what this project
calls a good build). It is now 60 — the case's own 12 fps — with the expensive measurement kept in the comment above
it. `docs/26` § 26.5.

## 22.6 What serial 24 does not fix

* **The cold wake and a process's first frame stay at ~380 ms** — the host-path instrument's number (§ 21.2's
  `380.9 cold`); on the glass the panel reports `first frame 579.545 ms after open` (`docs/15` § 15.6, and 575.96 ms in
  the log on this handset on 2026-12-08), so the figure to quote for a phone is ~578 ms, not ~380. The page already on
  the glass is drawn by that frame
  whether or not a bake happened, so no amount of rescheduling moves it. That is `docs/21` § 21.8 item 2: a cheaper
  blur.
* **The 398 ms is still spent** — on a tick that was idle. Nothing is lost, but a finger that goes down during that
  stretch is answered up to 400 ms late. One page per tick, rather than a pass over every page, is what would shrink it.
* **A frame in motion is still a whole page** (§ 21.5): agenda's mean after this is 45.68 ms against a 33 ms deadline.
  The spike is gone; the ~21 fps is not.
* **`/data` is the scarce thing**: 39.8 MiB free after all of this, and a 3 MB binary costs three copies of itself —
  `update/incoming`, the staged copy, and the retired bytes in `apps/previous/`.

## 22.7 What the installed artifact actually contains

Stated plainly, because it will otherwise be rediscovered as a "phantom regression" by whoever reads these numbers
next. The build tree this binary came from carries 29 modified `crates/lucina-glass/**` files from **another lane's
uncommitted work**, and 18 of them differ by more than whitespace and trailing commas — checked by hashing each file
with whitespace and punctuation stripped, old against new, since `cargo fmt` alone would not move that hash. Serial 23
and serial 24 were both built from that same state, so the *device* difference between them is this lane's `panel.rs`
and nothing else — the before/after above is sound, **on one condition that was not itself recorded**: that the other
lane's 29 files did not change between the serial-23 build and the serial-24 one. No per-serial hash of
`crates/lucina-glass/**` exists, so the common-mode argument rests on the two builds having been taken from the same
working tree in the same hour rather than on a digest that proves it.

But **the merged tree does not contain that other lane's core work, so a binary built after the merge is not the binary
on this handset.** Anyone comparing a future release against § 22.4's figures has to account for that, and the honest
reading of the storm difference (39.48 ms a frame against serial 23's 36.24) is that it sits inside the unattributed
core changes — neither claimed as a gain nor filed as a loss.
