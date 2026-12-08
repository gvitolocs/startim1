# 19 — A test suite that runs *on* the phone: `lucina-apptest`, sixteen verbs, and the numbers it refused to invent (2026-12-06, 13:30 →)

The owner's sentence, quoted as sent: **"also create and document a test suite for also furture app testing"**.
Everything before this document verified a release by hand: an `ssh` with a `sha256sum`, a log in `/tmp`, a benchmark
script that lived in `/tmp` and had to be retyped every time. That is not a test suite — it is how `docs/18` § 18.9
lost a whole benchmark run to one character of shell quoting, and how a discarded table of numbers came to be
published as a correction.

So this is the durable version: a suite **language**, an interpreter that runs on the handset, four suites in the
tree, and a report that carries its measurements instead of a verdict.

## 19.1 Why a file and not `#[test]`

A `#[test]` in this repository tests a function on the build host. The thing that has to keep working is a process on
a phone with 165 MB of RAM, no package manager, a rootfs rebuilt every boot and a framebuffer nobody is looking at.
You cannot `assert!` your way to that from a host: the assertions have to happen *there*, against `/dev/fb0`,
`/proc`, `/data` and the settings directory.

A suite is therefore a text file that says what must be true on the handset, and the runner — a 936 KB static armv7
binary — executes it there and streams the report back:

```
lucina-apptest run    <suite> [--case <name>] [--json] [--quiet]
lucina-apptest push   --ssh <host> --suite <file> [--binary <build>] [--case <name>]
lucina-apptest explain
```

Sixteen verbs, one line each, with `let` bindings at the top so a path is written once:

```
suite startim1-glass
let bin = /data/lucina/apps/lucina-app-glass
let log = /data/lucina/logs/panel.log

case "exactly one panel is running"
  only ${bin}
  alive ${bin}
end

case "a page key turns the page" timeout 60
  touch /dev/input/event2 250 key:102;key:139;key:139;key:158;key:102;key:139
  wait 2
  log ${log} contains key ->
end
```

`run exit out out-not log file write alive only dead touch env wait panel space skip fail` — and the parser refuses
anything else *by name*, listing what it expected. Every step keeps the line number it came from, because a report
that cannot point at the file is not a report. `tests/language.rs` (17 tests) walks the verb table in both directions:
every listed verb parses, every parsing verb is listed, every `panel` metric appears in `explain`. That is what keeps
`explain` from turning into a documentation lie.

## 19.2 Three refusals, enforced twice

This tool runs commands as root on someone's phone, so the safety rules are code and they run twice: once in the
parser, so a bad suite never becomes runnable, and once in the executor, so a hand-built step cannot reach `execve`
either.

1. **A suite can never name a flash write.** `fastboot`, `nandwrite`, `nanddump`, `flash_erase`, `mtd_debug`,
   `dd of=/dev/mtd`, `/dev/mtd*`, `/dev/block/*`, `/dev/diag`, `/dev/rcdiag` are refused as a `run` argument. The
   boundary is the *write*, not the name: `run /bin/cat /proc/mtd` and `file /dev/block/mtdblock5 exists` are allowed,
   because reading what the kernel probed is how a suite knows a driver came up. This is the rule from
   `docs/10-the-flash-write-is-a-bootloader-job.md` — a NAND write belongs to the bootloader — applied to the tool
   that has root and could otherwise do one by accident.
2. **`write` writes a setting.** Only under `/data/`, `/sys/class/leds/`, `/sys/class/graphics/` and `/run/lucina/`,
   one token, and it reads the value back: *wrote `40`, it reads `102` of `255`* is how `docs/17` proved the brightness
   setting reaches the lamp, and a driver clamp shows up in that line instead of in a passing test.
3. **`execve`, never a shell.** A step is an argv list handed to the kernel. `run /bin/sh -c echo x > /dev/rcdiag` is
   not a redirect — it is refused as a flash name, and it could not have been redirected even if it had not been.

`push` has the same problem in a different shape: `ssh HOST 'cmd'` runs a shell on the far side, so a filename is
untrusted input. Names carrying a quote, a space, `$ ` ` ` ; | & \ * ? ( ) < > or a newline are refused before a
connection is opened. Every copy goes to a scratch name, is hashed **on the handset**, and is renamed only when that
digest equals the digest of the bytes we sent — the rule `docs/13` gives the update system, applied to a test tool,
because a suite that ran from a half-copied file reports failures caused by the cable.

## 19.3 What the report says

One line per step, one per case, then a tally:

```
case the settings the user chose are still chosen: 2 steps, 120 s --
  ok   file /data/lucina/settings/brightness exists  /data/lucina/settings/brightness is a file, 3 B
  ok   file /data/lucina/settings/screen-off exists  /data/lucina/settings/screen-off is a file, 2 B

case the panel is started by the system, not by an SSH session: 4 steps, 120 s  [known-fail: ...] --
  ok   run /bin/cat /init  exit 0 — #!/bin/sh
  FAIL out lucina-app-glass  the output does not hold `lucina-app-glass`; it was: #!/bin/sh
  known: the panel is started by the system, not by an SSH session fails as parked -- the bug is still there

startim1-boot: 8 cases, 26 steps in 0 s -- 7 pass, 1 known-fail
```

Four rules in that output, each one there because its absence caused a wrong conclusion earlier:

* **A step that fails does not stop the case.** Bring-up's frame rate was believed for a long time because the checks
  were separate commands, and a failure early in a sequence hid the measurement that came after it (`docs/18` §
  18.9 threw a whole benchmark out that way). A suite that keeps going reports the whole picture, and the count says
  how much of it is wrong: in this suite's first glass run, three `panel` checks in one case failed one after another,
  each saying *"no `panel:` report in the 60 s this step waited"* — three refusals that name the same absence are what
  proved the report was missing rather than one metric being bad, and a fail-fast runner would have printed only the first.
* **A deadline is absolute.** A case says `timeout 200`; a step that starts late reports the lateness instead of
  silently extending the run.
* **Absent is not zero.** Every `panel` metric is an `Option`; a number that is not in the log *fails*, with the lines
  it did see. Reading a missing figure as `0`, or a tick as a drawn frame, is how an average came to describe the
  sleep instead of the animation (`docs/18`'s opening; § 19.4's second finding below).
* **`known-fail` is a parking lot that reports `FIXED`.** A parked case counts as neither pass nor regression, and the
  loudest line in the whole tool is the one that appears the day a parked bug stops existing. Deleting a check hides
  the fix as surely as passing it falsely does.

`skip` stops a case and says why; it is not a pass and the tally keeps it separate. Exit codes: `0` everything held,
`1` a case failed or a parked case fixed itself, `2` the suite could not be read or parsed — nothing ran, so nothing
was measured. `--json` prints the tally as one machine-readable line for the host that pushed.

## 19.4 What running it on the handset found

It found four things, and three of them were about the tools rather than the release.

**The panel's self-report is not a window, not a frame rate, and not on a schedule.** `panel:` blocks — the ones
`docs/14` and `docs/18` quote — come from `report()`, and the reason a suite cannot read one is the order of three
statements in the loop: the tick counter is incremented, then an idle tick `continue`s past the rest of the body, and
the report's `if frames.is_multiple_of(300)` test sits **below** the idle skip. (The line numbers this section used to
give were from an older file, and this repository publishes no `crates/` for a reader to check them against, so the
control flow is stated instead.) So `frames`
counts every lit loop tick whether it drew or not (the block says so itself: *"2164/2700 frames did nothing at all"*),
and a mark is printed only when the tick that lands on 300 happens to have something to draw. Everything else is
skipped. That is not a cadence but a lottery, and the gaps measured here — 1800, 4200, 9900 and 2100 ticks between
consecutive blocks in the same hour — are what a lottery looks like. A **dark** tick is a fourth thing: standby's
branch increments its own counter and `continue`s before the frame counter is reached, which is why `docs/15` § 15.4
says the rate under-counts on a blank glass while this section says a lit tick that drew nothing still counts. Both are
true of different ticks (`docs/26` § 26.10).

Measured, one panel process, counting the log's `frames in` lines: 16 page keys → nothing in 180 s; 60 keys → nothing
in 60 s; 400 keys → nothing in 70 s; 250 keys → one block; 30 keys with the lamp held at full and the never-dim
setting written first → nothing in 189 s, during which the process burned 9.2 s of CPU, so it was awake and working.
Writing `screen-off 0` and waking the glass with a touch — which is what `docs/18` § 18.2's benchmark does — changed
none of them. The blocks that *did* land read `36000 frames in 4261.1 s (8.4 fps)` then `38100 frames in 4420.8 s
(8.6 fps)`, which also says what the headline figure in every earlier report has always been: a **tick** rate averaged
over the panel's life, not pictures a second. `docs/14` § 14.4's 27–29 fps was a fresh process animating almost every
tick; a panel that has been up an hour and spends most of its life dark reports 8.4.

So a case that wants a number needs two blocks or it says so: the runner parses every block, subtracts consecutive
ones and asserts the **difference**, so a pass line reads `fps 25 >= 20 (the 300 frames between two reports)`; a
metric with no difference to take falls back to the run's value and the line says `(cumulative since the panel
started)`, never silently. The two numeric cases are parked with those numbers in their reason. The fix is one counter
for ticks and one for draws and `report()` called on a wall clock with per-window figures — an app release, not a
suite edit — and the day it lands, `FIXED` says so.

**A page key is a keypad event, and the suite was writing it to the wrong node.** `right;right;left` on
`/dev/input/event1` produced no `key ->` line and the runner said so, which is the correct answer to the wrong
question. `/proc/bus/input/devices` says `ms-msg20xx` — the digitiser, event1 — is `EV=9`, i.e. `EV_SYN|EV_ABS`, with
no `EV_KEY` bit at all; `7x27a_kp` on event2 is `EV=3` (`EV_SYN|EV_KEY`) with a key mask that decodes to exactly
217, 158, 139 and 102. The kernel drops an event whose *type* the device does not claim, and the write still succeeds
— so the injector reports that it injected, and nothing arrived. Keys go to event2 now.

**`touch` used to pass whatever happened.** The step printed "injected N event group(s)" even when the injector
exited non-zero, could not open the node, or was killed at the case deadline — which made every `log` and `panel`
check after it evidence about a finger that never touched the glass. It passes on exit 0 and fails with the
injector's own words otherwise.

**Two pushes in a row looked like a corrupt copy.** The scratch file was named `<target>.part`, so a second push
while the first was still hashing had its file renamed away underneath it, and the error reached the report as
*"the handset hashes it sha256sum:"* — the first word of the far side's message standing in for a digest, in a line
that claimed a mismatch. The scratch name now carries a pid and a sub-second nonce, and a reply whose first field is
not 64 hex characters is reported as *the handset would not hash the copy*, which is a different claim from a digest
that differs.

**The app calls "never dims" "dark after 0 s idle".** `/data/lucina/settings/screen-off` is minutes, and 0 means
never — `Idle::new` treats it that way, and `status()` prints *"never dark"*. But `reconfigure()`, the once-a-second
path that notices the file changed, prints `dark after {} s idle` with `off * 60` whatever `off` is, so the line that
appears the moment someone writes the never-dim setting says the opposite of it. It is one line, and it is listed
below rather than quietly patched, because that crate is another lane's and this suite has no business editing the
app it measures.

## 19.5 The four suites, and what the handset answered

Run on the handset against the release installed on it. The column below is **2026-12-08, serial 30 installed**, and
every figure in it is a summary line a suite printed on the phone rather than a number copied from the last edit; the
first run of these files, 2026-12-06 with serial 19 installed, was 8 cases / 26 steps, 11 / 52 in 392 s, 9 / 50 and
10 / 37 in 185 s, and the growth is the cases this project added since (§ 20.4, `docs/22`, `docs/25`).

| suite | result | what it guards |
|---|---|---|
| `startim1-boot.suite` | **8 cases, 30 steps — 7 pass, 1 known-fail** | what a reboot breaks: `/data` mounted with room, six apps still executable, `/dev/fb0`, `/dev/input/event1` and both backlight nodes back from the kernel, fonts present, the two settings still chosen, the clock knowing the year, the log on `/data` and not in `/tmp` |
| `startim1-glass.suite` | **19 cases, 139 steps in 292 s — 19 pass** | the launcher and the motion: exactly one panel, the installed bytes against the manifest, three screens' certified pixels, a touch/swipe/page key reaching the glass on the node whose `B:` mask actually claims each code, `brightness 40/100` becoming lamp `102/255` and the percent surviving the node value it becomes, the log the panel is writing being the file the suite reads, the bake landing on an idle tick, four turn windows against a deadline, the geometry, the free space |
| `startim1-appupdate.suite` | **9 cases, 70 steps in 5 s — 9 pass, no known-fail** | the update path, answered by the phone that runs it: the first case is a **relation** (`grep` of the state file against the pinned digest) so a file cannot stay green while describing history instead of a device — it fired on its own on 2026-12-08 and reported **3 pass, 6 FAIL** the moment the handset moved to a serial the pins did not name — then installed identity, state file against the bytes on the flash, nothing half-installed, the artifact in `incoming/` verifying, the staged copies against their records, two refusals that leave both binaries untouched, and `rollback --check` proving **serial 29 from `apps/previous`, two files** (`docs/25` §§ 25.3–25.5, `docs/26` § 26.4) |
| `TEMPLATE.suite` | **10 cases, 37 steps in 7 s — 8 pass, 1 known-fail, 1 skip** | the file an author copies: one case per verb group, a `skip` that stops a case and says why, a parked case, and the `panel` case that § 19.4 used to park — un-parked, because a report block became a window on a clock and there is a number to assert now |

The one that is *supposed* to fail is the boot suite's `the panel is started by the system, not by an SSH session`,
which is the honest version of a known gap — `docs/14` § 14.6 and `docs/11` § 11.7 are where that gap is documented
(§ 18.11 is the rollback bug, which is what an earlier version of this line pointed at): the panel is kept alive by a
shell loop started over SSH,
because putting it in `/init` means writing the boot partition, and that needs the owner's explicit word for that
exact write. The case parks the gap instead of hiding it, and will print `FIXED` the day `/init` names the panel.

## 19.6 How to run it

```sh
cargo test -p lucina-apptest            # 43 host tests, no handset needed

CARGO_TARGET_DIR=<target> cargo build --release -p lucina-apptest \
  --target armv7-unknown-linux-musleabihf

lucina-apptest push --ssh <host> \
  --suite crates/lucina-apptest/suites/startim1-glass.suite \
  --binary <armv7 build>                # copies the runner + the suite, verifies both digests, runs it there
```

Then: one push at a time, and redirect the run to a file rather than piping it through `tail`. A chained run behind a
pipe buffered everything, hit its own timeout, and the report was lost while the handset kept injecting events into a
phone nobody was watching — the remote runner survives a dropped `ssh`, so find it by its `/proc/*/exe` link and kill
that pid and no other.

## 19.7 Not claimed

* **No `panel` number is green on the handset yet.** Both numeric cases are parked for § 19.4's reasons; what is
  verified is the *reading*, against a captured real block, in `tests/execute.rs`.
* **Every `fps` figure in `docs/14` through `docs/18` is a tick rate, not pictures a second.** The report divides its
  frame counter by uptime, and that counter advances on ticks that drew nothing (§ 19.4) — the block itself prints how
  many, *"2164/2700 frames did nothing at all"*. The A/B comparisons in those documents still hold, because the same
  instrument was on both sides of each one, but `29.7 fps` was never 29.7 images.
* **It tests what is installed, not what the eye sees.** `--preview` output is compared against the digests
  `docs/18` certified, which proves the renderer; nothing screenshots `/dev/fb0`, so a driver-level fault that leaves
  the app's own output intact is outside this tool.
* **Three of the six shipped apps have no suite** (`lucina-shell`, `lucina-tailnet`, `lucina-timesync`). The verbs to
  write them exist, and the boot suite already checks their bytes and their executability.
* **The refusals are a wall, not a sandbox.** They stop a typo in a text file from becoming a flash write. They do not
  stop a determined `run /bin/dd`, because the tool runs as root on a rooted handset; the honest description of that
  boundary is in § 19.2.
* **`lucina-apptest` never installs anything.** It does not write `/data/lucina/apps` — that is `docs/13`'s updater's
  job — and its own scratch is `/data/lucina/apptest`.
