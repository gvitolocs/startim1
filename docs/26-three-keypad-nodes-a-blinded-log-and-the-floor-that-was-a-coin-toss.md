# 26 — Three keypad nodes, a blinded log, and the audit of what was already published (2026-12-08, 16:05 → 18:10)

Two hours, five releases (serials 26 to 30), four defects in the test harness itself, and one question from the Owner
that turned into a pass over the whole published corpus. The defects are listed first because they are the reason the
question could be asked: **a suite can be green about a thing it never observed**, and so can a document.

Nothing here writes a NAND partition. Everything is files under `/data/lucina` moved by `lucina-appupdate`
(`docs/13`), and `docs/10` is the document about why the flash is not reachable from here at all.

## 26.1 The rule, and the profile it exposed

The Owner's answer to "want me to cut serial 26?" was a standing rule rather than a reply: *install on device always*.
So installs stopped being a step this lane asks permission for and became something to perform and then measure. Three
merged commits touching the panel were owed to the handset — a hand on the glass asking the panel the way a shell does,
a page's photograph baked on a still tick rather than on the turn's first frame, and an instrument that prices every
animated element. Each was confirmed an ancestor of `main` before anything was built, and the build ran at a tree
printed clean at one named commit. That last detail is the point: `docs/22` § 22.7 had to carry a provenance caveat
because its binary contained another lane's uncommitted work. **The serials below are reproducible from the merged tree
and nothing else** — which is not the same as re-buildable (`docs/25` § 25.1: a rebuild is a different compilation).

The documented handset recipe builds the daemons with `--profile diana` (`opt-level = "z"`, `lto = "fat"`,
`codegen-units = 1`, `panic = "abort"`, `strip = true`) and does not build the glass at all; serials 24 and 25 got
theirs from a hand-run `--release`. Reaching for the profile the repository names after the OS produced **1,603,820 B**
where the phone had been running 3,205,728 B, and the reason to prefer it looked strong: `/data` had been sitting at
7,096 KiB free. It went on as serial 26. The prune that freed the space had already landed — `/data` answered
**112,112 KiB free** at push time — and the size turned out to be bought with the one thing this project has been
measured against since serial 17.

Three builds, one handset, one instrument, three runs inside twenty minutes so nothing else about the device changed:

| build | profile | code | a page's mean / worst | a turn's mean / worst | first frame cold / warm | px per drawing tick | ns/px |
|---|---|---|---|---|---|---|---|
| serial 25 | `--release` | before the three commits | 38.01 / 83.20 ms | 68.08 / 689.22 ms | 379.0 / 27.76 ms | 109,120 | 348 |
| serial 27 | `--release` | with them | 44.73 / 87.16 ms | 65.85 / 531.02 ms | 378.0 / 30.87 ms | 118,810 | 377 |
| serial 26 | `diana` | with them | 52.66 / 162.92 ms | 78.90 / 782.83 ms | 497.6 / 66.32 ms | 118,810 | 443 |

Read the rows in pairs and the two effects separate cleanly.

* **Profile, same code (27 against 26):** 44.73 ms becomes 52.66 (+18 %), its worst 87.16 becomes 162.92 (+87 %), a
  warm first frame 30.87 becomes 66.32 (2.1×). Identical pixels per tick — 118,810 both — so it is arithmetic, not
  behaviour: 377 ns/px against 443. `opt-level = "z"` shrinks code by choosing cheaper instruction sequences, and on
  this single core with no vsync (`docs/14` § 14.1) that is paid for in the frame.
* **Code, same profile (27 against 25):** a frame 18 % dearer **and** 8.9 % more drawn per tick (109,120 → 118,810 px,
  because the bake lands on a still tick and the fields own their areas) — but the turn gets cheaper: worst tick
  689.22 → 531.02 ms, the whole move 3,880 → 3,754 ms of wall clock. The opening tick of a turn is still 442–783 ms
  because the page being left is re-baked while the transition runs; that is the next thing worth attacking, and the
  instrument to price it is on the phone now.

Serial 26 was not a bad release, it was a mispriced one: 1.6 MB of space nobody needed, traded for time every gesture
spends. Serial 27 undid exactly that and nothing else. The rule this writes into the recipe: **daemons on
`--profile diana`, the panel on `--release`.** The idle daemons never draw a frame and do earn their 484 KB.

And the update suite, run against the phone for the ordinary reason of confirming an install, answered **9 cases,
50 steps — 3 pass, 6 FAIL**: the pins in the file no longer described the device, and the file said so in its own
first line instead of going green while describing history. That is `docs/25` § 25.5's guard firing in production
rather than in a sabotage run. Re-pinned it ran 9/52 with 9 pass; eleven minutes later serial 27 made it stale again —
a pinned suite is a renewable resource, and the guard is what tells you when to renew it.

## 26.2 Three keypad nodes, and the mask that drops in silence

`docs/12` § 12.8 pointed here, and the sentence it corrected was published for three days: the pages had the keypad on
`event2`/`event3` and the digitiser's node carrying keys it never advertised. `/proc/bus/input/devices` on this handset
holds seven devices and **three** keypads, and the `B: KEY` mask is the contract — `drivers/input/input.c` refuses an
event whose *code* is outside the writing device's bitmap, and `write()` still returns the byte count. **Silence is the
normal outcome of a mis-aimed injection**, and a suite step that "passed" because the panel printed nothing was passing
for the wrong reason. Three cases did exactly that.

The words are printed highest first, and word *n* covers codes 32*n* … 32*n* + 31 — so the last word printed is word 0:

| node | name | `B: KEY` | codes |
| --- | --- | --- | --- |
| `event1` | `ms-msg20xx` | none (`EV=9` = `EV_SYN` \| `EV_ABS`) | digitiser only (`docs/12` § 12.4) |
| `event2` | `7x27a_kp` | `2000000 0 40000800 40 0 0 0` | 102 HOME, 139 MENU, 158 BACK, 217 |
| `event3` | `7x27a_kp` | `c0000 0 0 0` | 114 VOLUMEDOWN, 115 VOLUMEUP |
| `event6` | `7k_handset` | `4 0 0 0 1c0800 0 0 0` | 107, 114, 115, **116 POWER**, 226 |

Two nodes named `7x27a_kp` with disjoint masks is the vendor driver splitting one physical keypad across two
`input_dev`s, and that is the trap: `event2` is the node that reads like "the keys", and it is the one with no volume
code on it. Volume is claimed by `event3` **and** `event6`; 116 by `event6` alone. The suite now injects volume on
`event3` — the narrower of the two claimants, so a pass cannot accidentally be a statement about the handset driver —
and the power key on `event6`, and the header carries this table so the next failure is read off a mask instead of
guessed at.

One number here was wrong when it was first written down, and it is worth keeping because it is small. The mask
`1c0800` was transcribed into the suite header as code 106 alongside 114/115/116. `0x1c0800` is bits 11, 18, 19 and 20
of word 3 — codes 107, 114, 115, 116: `0x800` is 2^11, and 96 + 11 is 107, not 106. Nothing downstream depended on 106
or 107 because neither is injected, **which is exactly why it survived an afternoon.** It is corrected in the header,
and the decode is reproducible from the arithmetic above rather than from a sentence.

## 26.3 The percent the panel invented

The third failure was in the settings-sheet case, and it was the interesting one. A drag to 4 % produced three numbers:

* the lamp node: `10` — correct, 255 × 4 / 100 = 10;
* the setting file: `4` — correct;
* the panel's own log: `brightness 3 %` — **wrong**.

The panel derived the percent from the node value on the way back out, and 10 × 100 / 255 truncates to 3. **One
setting, three numbers, and a doc comment that promised two of them were the same.** The suite had never caught it
because the case asserted the node and the file and never the logged percent against the asked percent.

The fix is not a rounding trick: a percent is a *request*, so the panel keeps it. The screen now stores the percent it
was given and reports that, and it decides whether a drag "changed" anything on the percent rather than on the level —
two asks can quantize to the same node value on a coarse ceiling while the setting still moved. A host test pins
4 % → `10` → "brightness 4 % (10/255)" and 3 % → `7`, plus the no-change rule. Shipped as serial 28, and the sheet case
asserts the logged line from now on.

## 26.4 A release that restarts the screen onto `/dev/null` blinds every log step

Serial 28 went on, the node and the setting file moved as they should — and `panel.log` did not change. The immediate
read was "the fix did not work", which was wrong twice over: the panel was applying the fix, and the file being read
was not where its output went.

```
readlink /proc/<panel pid>/fd/1 -> /dev/null
```

`/init` redirects the panel to `/data/lucina/logs/panel.log`, but the panel the **updater** started after an install was
started by code that opened all three stdio streams on `null`. The screen came back working and the settings came back
correct, and every `log` step in `startim1-glass.suite` — the ones that decide whether a sheet opened, whether a key
landed, whether standby darkened the glass — was asserting against a file the running panel had never written. **A
blind suite is worse than a failing one, because it reports the release as healthy.** This is `AGENTS.md`'s
"confirm the tail changed" rule seen from the other side: a tail that changes proves the file is alive, not that the
file belongs to the thing under test.

The updater now reads `/proc/<pid>/fd/1` of the process it is about to kill — at the same moment, and for the same
reason, that it already reads its `environ` — and passes it on, keeping the path only if the target `is_file()`. A
panel started on `/dev/null` or a socket yields nothing and the old behaviour stands. Two host tests, the second
exercising a real detached spawn and asserting that a line already in the file survives the append.

Two limits are recorded in the code rather than hidden, and one of them decided how the fix got proven:

* **The restart at the end of an install is performed by the updater already in memory**, so release *N* runs release
  *N* − 1's restart logic. A release cannot demonstrate its own spawn path on the handset it is pushed to.
* **Inheritance bootstraps from a predecessor that had a log.** A chain started by the old code stays on `/dev/null`
  until one panel is started by `/init`'s line.

So serial 29's own restart path was demonstrated by walking back over it on the handset, which is also the run that
`docs/19` § 19.5 cites for the update suite's two-file case:

1. Start a panel with `/init`'s exact command so the chain has a logged ancestor — `fd/1 -> /data/lucina/logs/panel.log`.
2. `lucina-appupdate rollback` (29 → 28): `state: serial 28 (from 29)`, `restart lucina-app-glass pid 3176: no
   supervised try left, started by the updater (pid 3222)`, `restored lucina-app-glass` — and **pid 3222 has
   `fd/1 -> /data/lucina/logs/panel.log`**. The updater in memory at that moment was the fixed build, and it inherited
   the log instead of nulling it.
3. `lucina-appupdate install --serial 29`: `state: serial 29 (from 28), pending marker removed`, the new panel pid 3290
   inheriting the same path, and `restart lucina-appupdate pid 3275: left alone: it is this install itself`. Re-checked
   six minutes later, 3290 is still the running panel with fresh `panel:` blocks in the file.

`install --serial 29` had to be reached that way rather than directly: it refuses a serial that is not above the
installed one, which is a guard doing its job. **Serial 29 is the first release record that names two members** — the
glass carried forward byte-identical, because 29 changed the updater and had no reason to recompile the screen, which
is the route `docs/25` § 25.1 opens — so `rollback --check` proves serial 29 with **two files**, and that is what the
suite asserts.

Serial 30 then showed the ordering law as a fact rather than a footnote: an ordinary `install` restarted the panel onto
`panel.log`, and the restart that did it was performed by serial 29's updater.

## 26.5 A floor that was a coin toss

`docs/22` § 22.5 said the storm threshold stayed where it is, and it was right for the reason given there. **It did not
stay there.** With the panel case re-run against serial 30, the same step on the same binary said four different
things:

| the same case, the same binary, four measurements | ticks in the window | against `ticks >= 100` |
|---|---|---|
| 17:28Z, inside the full suite | **89** | FAIL |
| 17:39Z, the case alone | **112** | pass |
| 17:40Z, the case alone | **97** | FAIL |
| 17:42Z, inside the full suite, floor 60 | **115** | pass |

The step asked for `ticks >= 100` in a case that also asks for `fps >= 12`. A lit report window is five seconds
(`docs/20` § 20.2 made a report block a window on a clock), so `ticks >= 100` **is** a 20 fps floor — and 20 fps is the top of the band this project's own
header cites for a good build (18.4–22.2 fps). The floor sat inside the spread of the quantity it was measuring, so it
flipped three times in fourteen minutes on one binary. It is now `>= 60`, which is the same claim as the case's own fps
step.

Lowering a floor to turn a run green is precisely the move this section is written against, so the argument is on the
record rather than implied: the threshold was **wrong before any run of serial 30 happened**, because it contradicted
the step two lines below it. What did not change is the number that matters, and it stays in the comment above the step
so nobody has to re-derive it — in that storm the panel spends **46.84 ms drawing and 7.25 ms writing** a tick, moving
**152,818 px, 99.5 % of a page, every tick**, and 71 of 89 ticks miss a 33 ms deadline. A turn repaints both pages
because the region table takes its structural full pass while a transition is in flight (`docs/21` § 21.4's ramp). The
green full-suite run beside it reads 115 ticks at 22.9 fps, 35.56 ms drawing + 6.08 ms writing, 152,994 px (99.6 % of a
page), worst 79.3 ms. `draw_ms <= 60` is the step that fails when the re-bake gets worse; the tick count is not the
measurement, and now nothing in this corpus pretends it is.

## 26.6 A transcript that stops mid-run still looks like a report

The first push of the glass suite produced 35 lines and then nothing: four cases, a fifth case header, no summary. The
local command was gone; the handset was not — the same suite was still running there six minutes later, its `fd/1`
pointing at a pipe, its parent an `sshd` for a connection that no longer existed. **The output had nowhere to go**, and
a transcript four cases long is indistinguishable from a suite that only had four cases except by the summary line that
is missing. The orphan was killed (a specific pid this session started) and the re-run finished in 293 s; the orphan had
been alive for twice that.

The first fix was written up before it was run, and an hour later it failed on one word:

```
/bin/sh: tee: not found
```

`/bin/sh` on this phone is busybox, which carries a `tee` *applet* — `busybox tee` works — but there is no `/bin/tee`
entry, so the PATH has no `tee` in it. Measured: `ls /bin | grep -E '^(tee|tail|cat|mkfifo|nohup)$'` answers `cat`,
`mkfifo`, `tail`. Nothing about the design was wrong; the assumption that the far side is a normal Linux shell was. So
the copy moved into the runner, which is the part of this chain whose bytes the project builds, signs and verifies:
`lucina-apptest run <suite> --report <path>` mirrors everything it prints into that file as it goes, flushed on every
write so a session that dies leaves the part that happened, and writes `<path>.rc` with the tally's exit code when the
run ends. `push` passes the flag, keeps streaming over the one ssh session, and reads both files back. If the copy
fails on the phone — `/data` full, say — the runner says so once and **finishes the suite** instead of losing the
measurement for the sake of the record of it.

Then the thing that had been skipped the first time was done: it was tested on the device. Killing a run's `ssh` 25 s
into a 121 s case makes `push` exit 2 with

```
lucina-apptest: the run printed no summary line, so this transcript is incomplete (3 lines read back, ssh exit -1);
a transcript of 3 lines was kept on the handset at /data/lucina/apptest/startim1-glass.report; the suite may still be
running there
```

and the handset held exactly those three lines. An earlier version of that message asserted "the report is on the
handset at X" — and the first time it printed, X did not exist, because the `tee` run above had written nothing at all.
The location is now a question asked of the far side (`test -s`, `wc -l`) and the message says only what that answer
supports.

What the mirror does **not** buy, measured: in that same test the device-side transcript stopped at 178 bytes and never
grew, and no `.rc` appeared — killing the local `ssh` makes sshd hang up the remote shell, and the runner died with the
session. The 17:16Z incident was the other kind: the *link* died and the session did not. So this is a record of what a
run reached, not a guarantee that a run survives its connection; detaching it would be that, and it is not what this
is. The claim being made is the smaller one: **a suite that leaves no tally can no longer be read as a suite that
passed.**

## 26.7 The question, and the two premises that were wrong in it

The Owner's question, in full: *"check whether the published docs contain this kind of defect: the cause was X, but the
cited evidence only shows Y … Did you check that what you published is real? For example, was the 22.3 fps / 27.09 ms
figure in section 18.7 measured while the panel was dark or with a second panel running?"* Answered with greps against
the public repo and the handset, not with recollection — and two of its premises did not survive being looked up.

* The sentence quoted as § 15.4 is not in `docs/15`: that section is *"What the areas table cost, and what it costs
  now"*, and no published line anywhere reads "137–515 ms". The claim being remembered is `docs/18` § 18.12 — *"The
  swipe pass's 515–1382 ms outliers are a page turn to a screen whose plates were never built"* — repeated as standing
  guidance in `AGENTS.md` and quoted back as settled fact in `docs/21`.
* `AGENTS.md`'s log rule is not "if the file exists, the tail is trusted". It is *"read it to learn what the device is
  doing, and confirm the tail changed before believing a write landed"* — which asks for a change, not for trust. § 26.4
  is what happens when the rule is followed exactly and still does not cover the case.

**The 515–1382 attribution is the defect, and it is worse than misattribution: the numbers have no evidence attached
anywhere.** Those figures appear once each in the corpus — in the sentence itself and in the `docs/21` line quoting it.
The § 18.7 table they are supposed to come from has no `worst` column at all (its rows are fps, px/frame,
drawing+writing ms, missed-deadline counts), and `docs/18`'s own pass table **defines** the swipe pass as the one
exercising "plates that were never built" — so citing that pass's slowest frame as the evidence for that cause is
circular. The raw reports are gone from the build host: a search of the log tree for those figures returns the
sentences, not the measurements. **So: no, the measurement does not support it, and it had not been verified.** What a
pass report gives is one maximum for a whole five-second window with nothing saying which frame it was; "a page turn to
a screen whose plates were never built" is a story about a specific frame, told from a number that cannot be about a
specific frame. `docs/18` § 18.12 and `AGENTS.md` now say so in the sentences that carried them.

**What the same claim looks like when it *is* measured**, for comparison: `docs/21` § 21.4 got the mechanism inside one
run — a turn arriving at a screen with a backdrop open costs a **385 / 408 ms** tick, a turn arriving at the page that
sets no backdrop opens at **56 ms**, and the blur is priced at **259.384 ms** for one call. That is a controlled
difference with both cases named, and it explains a ~400 ms opening tick. It does not reach 1382 ms, and the cause it
names is a backdrop bake, not "plates never built". Today's release goes further: the bake moved to an idle tick, the
glass suite asserts it, and the same build measures a four-turn window whose worst frame is 58.7 ms — so the published
sentence described a cost the shipped code had already taken out of the turn, and it was still published, twice, as the
explanation for the tail.

**The 22.3 fps / 27.09 ms figure, asked about directly.** `docs/18` states the conditions — same handset at uptime
~47,000 s, same script, *"exactly one panel process at a time"*, and `--screen-off 0` on every run so standby never
dims a measurement. That was the practice: the check was `ls -l /proc/[0-9]*/exe | grep -c app-glass`, because this
image has no `pgrep` (`docs/14` § 14.6). But the honest answer is that **no artifact proves it for those cells** — the
serial 17/18/19 reports are not on this host, so "one panel, lit" was a sentence rather than a field in a file. It is
falsifiable now and it is checked now: `exactly one panel is running` is a case in the glass suite, and every `panel`
step prints its window's `dark` count beside its fps, so a rate measured on a blank screen is visible in the line.
Publishing a table whose only guarantee lives in the prose above it is what let this question be asked at all.

## 26.8 The audit: eight published sentences their own evidence does not carry

The wider question — does the corpus contain this defect *elsewhere* — went to a full pass over `docs/01`–`docs/25`,
`README.md` and `AGENTS.md`: thirty-six charges. Every one was re-checked against the exact line it named, because this
section already caught an automated pass inventing its citations (a commit in neither repository, a `bench.rs` that has
never existed in that crate's history, a pixel count the docs never printed). Three charges did not survive; § 26.10
records them, because a correction that only reports its hits is not a correction. The rest are fixed **in the
sentences that carry them**, not in a footnote.

| the published claim | what the line actually shows | where it went |
|---|---|---|
| `docs/18` § 18.5 prices a release with 112,115 → 84,512 px and 32.91 → 28.42 ms, "a quarter of the pixels bought a tenth of the time" | those four numbers appear nowhere else in the repository. The table in § 18.7, **the same document**, gives 111,967 → 86,676 px against 56.07 → 18.66 ms: pixels fell 23 %, drawing fell 67 %, so the surviving evidence points the other way from the sentence built on it | § 18.5 restated on the § 18.7 numbers, with the quartet named as an unarchived run |
| `docs/18` § 18.12's 515–1382 ms, and the ~400 ms worst "because a process's first frame is 563–578 ms" | § 26.7: no artifact carries either figure; 400.9 ms — the one `worst` that *is* published — is a draw-cost bucket top, and 563–578 ms is wall clock from `open()`. **They are not the same quantity** | § 18.12 separated into measured and inferred |
| The four removed decorations "cost **155 ms of blits on a device that has 33 ms**" | the same section derives 155 ms from `blit`'s 500–690 ns/px over **two whole pages** — the price of the mechanism, which has no fast path for a flat slide, so a plain slide drawn with it costs the same milliseconds. Nothing isolates the decorations' share | `docs/20` § 20.3/§ 20.7 and `README.md` attribute it to the two full-page blits, and name the single-variable test as not run |
| "The cold wake and a process's first frame stay at ~380 ms" | the only 380 in the corpus is `380.9 cold` in `docs/21` § 21.2 — the **host-only** instrument (§ 21.6's own limits say §§ 21.1–21.5 are a host path). § 21.8's on-handset table has no wake row. On the glass the same event is `first frame 579.5 ms after open`, and 575.96 ms is in the device log today | `docs/21` § 21.8, `docs/22` § 22.6 and `README.md` label the host path and carry the handset figure beside it |
| "`docs/21` § 21.8's 46–48 ms … **on the host path**", in `AGENTS.md` | `docs/21` prints "On the handset:" directly above that exact table and `README.md` says "Measured on the handset" — one table, three documents, two provenances | corrected to the handset |
| "RAM is the strong one, and it is not close. A peak resident set of 118,888 kB" | the table's next row says the render target was `ready 1920x1080` **on the build host** against the handset's 320×480 — so the 55 MiB above idle belongs to a canvas this phone would never allocate. Disclosed in the table, absent from the paragraph drawing the verdict | `docs/23` § 23.1 carries the resolution into the argument and states the defensible claim (a 62 MiB *idle* footprint does not fit in 155,420 kB) |
| A citation given as "`docs/18` § 18.11's honest version" of an `/init` supervision gap | § 18.11 is the rollback bug; the string `init` does not occur in `docs/18` | `docs/19` now points at `docs/14` § 14.6 and `docs/11` § 11.7, where it lives |
| "The most expensive single operation ever measured **on this board**", and "**Two independent confirmations** came out of the same artifact" | the 259.384 ms row is the host-path instrument, and "independent" followed by "same artifact" refutes itself: one binary, one run, two readings, with the glyph and blend caches warming across both | `docs/21` §§ 21.4 and 21.8 say *this instrument* and *one artifact, two readings* |

The pattern is not carelessness. Seven of the eight are a **provenance or a scope lost between the table and the
sentence about the table** — the measurement is real, and what got inflated on the way into prose was where it came
from or how far it reaches. That is why the fixes are in those sentences.

## 26.9 The load average that was not the panel

One charge turned into a measurement rather than a retraction, and it is the clearest instance of "cause X, evidence Y"
in the corpus. `docs/14` § 14.4 read: *"The cost of holding it is visible in `/proc/loadavg`: **8.15**, because ~30 ms
of every 33 ms period is the raster itself"*, and `AGENTS.md` carried "the load average it costs" forward as a property
of the panel for two days.

Thirty milliseconds of every thirty-three is 0.9 of one runnable thread. It cannot make 8.15. So the device was read:
`/proc/stat` on this handset has one row below the aggregate — one core — and ten seconds of it with the panel at rest
printed `user 33`, `system 85`, `idle 866`, `iowait 16` jiffies: **11.8 % of the core busy**, with `/proc/loadavg`
reading **8.05 8.07 8.12 1/106** in the same breath. The task census explains the gap: 8 tasks in `D (disk sleep)`, 1 in
`R`, 93 in `S`, and the eight are `voicememo_rpc`, `krtcclntd`, `krtcclntcbd`, `kbatteryclntd`, `kbatteryclntcbd`,
`kinteractiveup`, `khsclntd`, `kworker/u:3` — the vendor platform's own clients, none of them the glass. Linux folds
uninterruptible tasks into the load average, and on one core running work cannot exceed about one, so nearly all of the
8 is I/O-blocked kernel clients.

**The published cause is not merely unsupported, it is contradicted by a command that takes four seconds.** The
corollary matters more than the correction: **`/proc/loadavg` is not a busyness signal on this handset**, and no figure
in this project should be argued from it again. What the retained canvas actually costs is measurable and is not the
load — the panel's own jiffies deltas and drawing milliseconds, which `docs/15` § 15.6 reports at rest. The same rest
sample is also where the "73 % of a core" comparison should have come from: that figure appears once in the corpus,
with no sample behind it, as the pre-standby baseline — so `docs/15` § 15.4 now says what is missing there.

## 26.10 Three charges that did not survive

* That `docs/15` ("the `fps` line under-counts when the glass is dark — `frames += 1` sits after the dark `continue`")
  contradicts `docs/19` ("`frames` counts every lit loop tick whether it drew or not"). The shipped source settles it:
  the dark branch increments a separate `dark` counter and `continue`s **before** the frame counter, and the
  "drew nothing" test comes after it. Both documents are right, about two different ticks — a dark tick never reaches
  the counter, a lit tick that drew nothing does. What *was* wrong in `docs/19` was a list of source line numbers
  belonging to an older file — numbers no reader of this repository can open anyway, because it publishes no `crates/`.
  § 19.4 now states the control flow instead of the offsets, and cross-links `docs/15` § 15.4 so the two sentences are
  read as two ticks rather than a contradiction.
* That `docs/18` § 18.7's staged-bundle A/B contradicts `docs/25` § 25.1's "serials 17 and 18 are unrecoverable".
  `AGENTS.md` already discloses the prune, names the serials the route still holds, and says a table for 17 or 18 today
  would mean "rebuilding those trees and hoping the digest comes out the same". Already said is not a defect.
* That `docs/14` § 14.2's "~154 ms, which *is* the 6.5 fps" is circular because 1000 / 6.5 = 153.8. The section's
  conclusion is raster-versus-bus, the bus is measured independently at 5 ms, so 154 − 5 is a legitimate subtraction.
  What survives from that charge is a different thing, and it is the most common shape in this whole audit: **the same
  quantity published twice at a fourfold difference with nothing reconciling them.** `docs/14` says a whole-page raster
  costs ~154 ms; `docs/21` § 21.2 prices a whole page at 36–44 ms. Both are labelled measurements; the gap is three
  releases of memoisation and two different instruments, and no published sentence said which one a reader should hold.
  `docs/14` § 14.6 now does.

## 26.11 Serial 30, and the tallies measured on it

`diana-30.star1`: **3,874,994 B**, sha256 `77114319224b2732b420b7abf2a8a839…`, two members —
`lucina-app-glass 3238684 6949d5c29b4ff227…` and `lucina-appupdate 635388 e313f4058a53d722…`, key `1917f5ee6197c1fd`,
installed `2026-12-08T17:21:57Z` with the restarted panel inheriting `panel.log`.

Re-read from the phone after this page was written, because a release record is the easiest thing in this repository
to age: `installed serial 30 version 2026.12.08-30`, both members **matches**, `previous serial 29 (bytes claimed by
apps/previous)`, `rollback: serial 29 restorable from apps/previous`, `pending: none`, the running panel's `fd/1`
pointing at `panel.log`, and `/proc/loadavg` at **8.10** with a panel that had drawn nothing — § 26.9 in one line.

Serial 30's other change belongs here because it is the same shape as § 26.4 — an assertion about a code path the
binary never takes. The volume case had asserted, since it was written, that the panel reports the missing audio mixer
node. The failure it was catching had **never happened**: the panel opens that node with create semantics, so on a
handset with no audio driver the first press *made* a 10-byte regular file at `/dev/lucina-audio-ctl`, the write
succeeded, and the panel logged a volume level it had delivered to nobody. Confirmed on the device: a regular file (not
`c`, which is what a vendor node would be) dated to the case. Two published statements were false at once — the code
comment's claim that the write fails with `ENOENT`, and the suite's claim that the panel says what it could not do. The
panel opens the node instead of making it now, with a host test pinning both branches; the fabricated file was removed
before serial 30 went on, so the fixed panel met the state the fix is for. The case passes with `/dev/lucina-audio-ctl`
**still absent** and the string present — 25 times in that run, and 75 when this page was re-checked against the same
release later the same evening. The assertion is presence-with-the-node-absent; the count grows on its own, because
`panel.log` is append-only, so quoting it is a timestamp and not a threshold.

Four tallies, all measured on the phone rather than copied from the last edit:

| suite | result |
|---|---|
| `startim1-boot` | **8 cases, 30 steps — 7 pass, 1 known-fail** |
| `startim1-appupdate` | **9 cases, 70 steps in 5 s — 9 pass**, no known-fail; left `…report` (7,987 B) and `…report.rc` (`0`) on the phone |
| `startim1-glass` | **19 cases, 139 steps in 292 s — 19 pass**, no FAIL and no known-fail |
| `TEMPLATE` | **10 cases, 37 steps in 7 s — 8 pass, 1 known-fail, 1 skip** |

The template run taught something on its own: it came back with a FAIL because its `file … size 3177064` step is a pin
on the installed glass, and serial 30 changed that size to 3,238,684. **That failure is the verb behaving exactly as its
comment claims** — a `size` step is exact, so it is a release detector — but a template that is red on arrival teaches
the wrong lesson, so the pin is re-taken from the phone and the comment now names the state file as the place to re-read
it from. `docs/19` § 19.5 and `README.md` published 8/26, 11/52 and 9/50 steps; those rows are now what the suites
printed, and the sentence about "the two numeric `panel` cases are parked" is stale — the panel case in `TEMPLATE` was
un-parked when the report became a window on a clock, and it has been green since.

## 26.12 Not proven

* **Two tallies in this page were written before the runs they describe had ended**, twice in one hour. First the update
  suite's header claimed the glass suite was green an hour before it finished, with a step count borrowed from an older
  file; then a "139 steps in 308 s — 19 pass" tally and a fourth tick figure went in while the output file was still
  growing. Both were caught by re-reading the file, not by reading the write-up. Every figure above is what the artifacts
  printed after their runs ended, and the 293 s / 292 s pair is that check, not a typo.
* **Every keypad result is still a byte written to a vendor node by a test tool.** § 26.2 makes the injections land on
  the node that claims the code; no human finger has pressed one of these keys against this UI (`docs/12` § 12.8).
* **A release cannot demonstrate its own restart path on the handset it is pushed to**, and § 26.4's proof runs through a
  rollback to get around the ordering. The general case — a first install onto a device whose chain has never had a log —
  is bootstrap-by-`/init` and is not measured here.
* **The tick window is still clock-scoped.** `docs/22` § 22.5's point stands: this handset has no vsync to time against,
  so no threshold on a tick count means "the turn was smooth". The floor moved to a number the case can hold, which is
  not the same as the step becoming a measurement.
* **One handset, one core, no floor claimed.** § 26.1's A/B is three runs inside twenty minutes on one device; nothing
  here is a frame-rate guarantee or a comparison against another build. The `ns/px` column is the panel's own arithmetic
  over its own report.
* **Serials 22–24 carry the provenance caveat in `docs/22` § 22.7**; serials 26–30 do not, and that difference is the
  point of § 26.1's "built at a tree printed clean".
