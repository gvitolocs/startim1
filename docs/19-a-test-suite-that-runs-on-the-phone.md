# 19 — A test suite that runs *on* the phone: `lucina-apptest`, seventeen verbs, and the numbers it refused to invent (2026-12-06, 13:30 → 2026-12-08, 23:53)

The owner's sentence, quoted as sent: **"also create and document a test suite for also furture app testing"**.
Everything before this document verified a release by hand: an `ssh` with a `sha256sum`, a log in `/tmp`, a benchmark
script that lived in `/tmp` and had to be retyped every time. That is not a test suite — it is how `docs/18` § 18.9
lost a whole benchmark run to one character of shell quoting, and how a discarded table of numbers came to be
published as a correction.

So this is the durable version: a suite **language**, an interpreter that runs on the handset, eight suite files in the
tree, and a report that carries its measurements instead of a verdict.

## 19.1 Why a file and not `#[test]`

A `#[test]` in this repository tests a function on the build host. The thing that has to keep working is a process on
a phone with 165 MB of RAM, no package manager, a rootfs rebuilt every boot and a framebuffer nobody is looking at.
You cannot `assert!` your way to that from a host: the assertions have to happen *there*, against `/dev/fb0`,
`/proc`, `/data` and the settings directory.

A suite is therefore a text file that says what must be true on the handset, and the runner — a static armv7 binary,
966,176 B at `26f7ff1c…` in the build installed on the handset on 2026-12-09 and hashed there (§ 19.8) — executes it there
and streams the report back:

```
lucina-apptest run    <suite> [--case <name>] [--json] [--quiet]
lucina-apptest push   --ssh <host> --suite <file> [--binary <build>] [--case <name>]
lucina-apptest explain
```

That block is the tool's own interface. The second line is reached through `scripts/apptest.sh`, not typed: § 19.6 is
what the script does and why, § 19.8 is the run that made it necessary.

Seventeen verbs, one line each, with `let` bindings at the top so a path is written once:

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

`run exit out out-not log file write alive only dead touch env wait panel space skip fail` — seventeen, counted off the
table and not off a heading, and the parser refuses anything else *by name*, listing what it expected. Every step keeps
the line number it came from, because a report that cannot point at the file is not a report. `tests/language.rs` (17
tests) walks the verb table in both directions: every listed verb parses, every parsing verb is listed, every `panel`
metric appears in `explain`. That is what keeps `explain` from turning into a documentation lie — although it cannot keep
*this document* from one. Its H1 and the line above the example both said "sixteen", from this file's first commit
(2026-12-06) until 2026-12-11, while the seventeen names in the sentence above were correct the whole time: a count
written from memory, which no test reads. The table is guarded, prose is guarded by nobody — which is why the number now
sits beside the names it counts. The commit that made it say so (`538e363`) then announced it had corrected *four* such
places, and there were five: this file's H1 and its § 19.1, the README's prose summary, the README's `docs/19` row in
the Layout table, and the AGENTS.md index entry. Same defect one layer up, three minutes later, caught by `git grep`
rather than by a reader — which is the only kind of guard prose can have.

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
case the settings the user chose are still chosen: 2 steps, timeout 120 s --
  ok   file /data/lucina/settings/brightness exists  /data/lucina/settings/brightness is a file, 3 B
  ok   file /data/lucina/settings/screen-off exists  /data/lucina/settings/screen-off is a file, 1 B

case known-fail parks a bug instead of deleting the check: 1 steps, timeout 120 s  [known-fail: a step that always fails, to show the shape] --
  FAIL fail TEMPLATE: this line is supposed to fail, and a parked case counts as neither pass nor regression  TEMPLATE: this line is supposed to fail, ...
  known: known-fail parks a bug instead of deleting the check fails as parked -- the bug is still there

TEMPLATE: 10 cases, 37 steps in 7 s -- 7 pass, 1 FAIL, 1 known-fail, 1 skip
```

Two corrections to this section's own sample, both of them this tool eating its own cooking. The case header used to print
`31 steps, 300 s` — the second number was `case.timeout_secs`, a **limit**, in the position and format the eye reads as a
duration, and it survived until a run whose cases had deliberately different limits put the two numbers a screen apart;
`run.rs:100` prints the word `timeout` now (`docs/28` § 28.7). And the parked case that used to be quoted here, from the
boot suite, was not parked on a bug at all: it was a capture limit in this runner, told in § 19.8. The `known-fail`
example is now the template's own deliberate one, and the boot suite's tally reads *8 pass, nothing parked*.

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

So a case that wants a number needed two blocks or it said so: the runner *used to* parse every block, subtract
consecutive ones and assert the **difference**, so a pass line read `fps 25 >= 20 (the 300 frames between two reports)`;
a metric with no difference to take fell back to the run's value and the line said `(cumulative since the panel
started)`, never silently. The two numeric cases were parked with those numbers in their reason. The fix is one counter
for ticks and one for draws and `report()` called on a wall clock with per-window figures — an app release, not a
suite edit — and the day it lands, `FIXED` says so.

**That paragraph is history now, and it landed the way it says it should: an app release.** `report()` writes on a wall
clock and counts the frames since its previous block, so a block *is* a window — the log reads
`panel: 152 frames in 5.0 s (30.2 fps), screen build` while lit and `panel: 0 frames in 60.0 s (0.0 fps), screen build`
while dark (2,239 of those 5 s headers in the 4,037,535 B file) — the subtraction is gone from the reader so a suite
cannot mistake a lifetime average for the seconds it was measuring, and a pass line says
`fps 22.3 >= 12 (the newest window closed after the case's last step)`. The numbers the parked cases could not take
then are ordinary steps today: `fps >= 12`, `ticks >= 140`, `drew <= 20` and `dark <= 0` all pass in
`startim1-glass42b.report`, read on 2026-12-09 at 10:02Z, and that report holds no `known-fail` line at all — the two
parked cases were un-parked as ordinary steps once the app reported a window, which is the outcome the parking lot
exists to make visible rather than permanent.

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

## 19.5 The eight suite files, and what the handset answered

Run on the handset against the release installed on it. The column below is **2026-12-08, serial 40 installed**, and
every figure in it is a summary line the phone wrote into its own report file (`/data/lucina/apptest/<suite>.report`,
with the exit code in the `.rc` beside it) rather than a number copied from the last edit; the first run of these files,
2026-12-06 with serial 19 installed, was 8 cases / 26 steps, 11 / 52 in 392 s, 9 / 50 and 10 / 37 in 185 s, and the
growth is the cases this project added since (§ 20.4, `docs/22`, `docs/25`, `docs/27`, `docs/28`, `docs/29`). The eight
files themselves live with the tool, in `crates/lucina-apptest/suites/` in the port worktree and not in this checkout, so
their case and step counts are quoted from there — a reader of this repository can ask the handset for the same numbers by
running one, but cannot open the files here.

| suite | result | what it guards |
|---|---|---|
| `startim1-boot.suite` | **8 cases, 33 steps in 0 s — 8 pass, nothing parked** | what a reboot leaves standing: `/data` mounted with room, six apps still executable, `/dev/fb0`, `/dev/input/event1` and both backlight nodes back from the kernel, fonts present, the two settings still chosen, the clock knowing the year, the log on `/data` and not in `/tmp` — and the `/init` supervision that used to be this file's known-fail (below) |
| `startim1-glass.suite` | **23 cases, 232 steps in 378 s — 23 pass** | the launcher and the motion: exactly one panel, the installed bytes against the record that signed them, three screens' certified pixels, the sheet's four cards and the tiles whose coordinates moved when the airplane row went in, a touch/swipe/page key reaching the glass on the node whose `B:` mask actually claims each code, `brightness 40/100` becoming lamp `102/255` and the percent surviving the node value it becomes, both lamps dark with the glass, the log the panel is writing being the file the suite reads, the bake landing on an idle tick, four turn windows against a deadline, the geometry, the free space |
| `startim1-net.suite` | **6 cases, 52 steps in 1 s — 6 pass** | the reader as shipped: its bytes claimed by `staged/37/update-record`, a fixture page painted through `--render` with no wire and no window (460,815 B, exact), a dead address that answers in a sentence and exits 1 instead of hanging, the memory card read over `file://` with no radio and no server, and one TLS fetch over the air the handset is sitting on |
| `startim1-radio.suite` | **2 cases, 59 steps in 167 s — 2 pass** | the airplane window: the cut the kernel agrees to, the second press that ends it, **130 s in which nothing touches the glass** and the deadline gives it back anyway, the mark on tmpfs appearing with the link down and vanishing after it, `default via` missing from the routing table while the radio is cut and present after every one of the three give-back paths, and one packet reaching `1.1.1.1` and coming back (`docs/28` § 28.3, § 28.6) |
| `startim1-appupdate.suite` | **9 cases, 141 steps in 8 s — 9 pass, no known-fail** | the update path, answered by the phone that runs it: the first case is a **relation** (`grep` of the state file against the pinned digest) so a file cannot stay green while describing history instead of a device — it fired on its own on 2026-12-08 and reported **3 pass, 6 FAIL** the moment the handset moved to a serial the pins did not name — then installed identity, state file against the bytes on the flash, nothing half-installed, the artifact in `incoming/` verifying, the staged copies against their records, two refusals that leave both binaries untouched, and `rollback --check` proving **serial 39 from `apps/previous`, one file** (`docs/25` §§ 25.3–25.5, `docs/26` § 26.4, `docs/28` § 28.5) |
| `startim1-timesync.suite` | **4 cases, 48 steps in 17 s — 4 pass** | the clock as shipped: exactly one instance, `/bin/date` answering this year, the `default via` line that has to exist before the service dials anything, two `--once` rounds of which the second must say `moved by 0 s` (the proof a second sync does not drag the clock), the installed bytes plus the release record that *does not* name them, and a case that cuts the radio with the airplane tile and asks the clock whether it can reach anything — `exit 1` with no `clock set from` while `wlan0` is down, the server named again after the tile's give-back |
| `startim1-tailnet.suite` | **5 cases, 53 steps in 20 s — 5 pass** | the thing this phone is sshed through: the status file at mode 600 with the three fields that mean the feature (`"state":"running"`, `"hostname":"startim1"`, `22=127.0.0.1:22`), the node key on `/data` private with both tmpfs spellings proven absent, the tunnel's own bytes pinned, exactly one `sshd` listener in state `0A` before the port-22 bridge can mean anything, the name file proven written *and* proven unread, the tunnel proven to have no netdev so the phone's own programs route around it, and one instance still alive after a 12-second airplane window |
| `TEMPLATE.suite` | **10 cases, 37 steps in 7 s — 7 pass, 1 FAIL, 1 known-fail, 1 skip** | the file an author copies: one case per verb group, a `skip` that stops a case and says why, a parked case, and the `panel` case that § 19.4 used to park — un-parked, because a report block became a window on a clock and there is a number to assert now. The **FAIL is the file working as written**: its byte pin still names serial 30's glass, so `file … size 3238684` reads `3409408 B, expected 3238684` against 40. A template whose numbers are frozen is a demonstration of the drift guard, and re-keying it is the release's job, not the copy's |

**2026-12-09, and only the radio row moved.** `startim1-radio.suite` grew a third case (`docs/30`), then went *red* on
a release that changed no pixels, which is the lesson this table exists to make possible: the same 82 steps answered
**1 pass, 2 FAIL** against serial 42 at 08:16Z after answering **3 pass** against serial 41 at 07:55Z, because
`radio::apply` reads `operstate` once at the instant after `ip link set wlan0 up` returns and that instant said
`dormant` three times out of four where thirteen minutes earlier it had said `up` four times out of four. The route was
restored in every one of those give-backs, and the phone was reachable throughout. The gate was quoting a moment, so the
gate moved: 85 steps now, with the needle on the clause that survives (`default via` **and** `is back`), six seconds for
the link to settle, and one duplicate clause deleted because `Step::Log` scans from the *case* start and would have
passed the deadline half on the tile half's sentence. Against serial 42: **3 cases, 85 steps in 201 s — 3 pass**, `rc`
= `0`, report 7,675 B `b47ca156…`. The row above is the serial-40 run and these are the current ones.

**The rest of the table has been re-keyed to serial 42 and re-run, and the glass came back green on the case that was
red forty minutes earlier.** `startim1-glass` and `startim1-appupdate` pin installed bytes and a record path, and those
pins are re-keyed by running them, not by editing them: at 42 they assert `staged/42` — whose record is 316 B and names
one member, `lucina-app-glass 3410660 0ffa6882…` under key `1917f5ee6197c1fd` — and `apps/previous` holding serial 41's
`e560a9ea…`. Read out of the phone's own report files, with the `rc` beside each: appupdate **9 cases, 161 steps in
10 s — 9 pass**, `rc` = `0`, 16,472 B `54eb4c8e…`; timesync **4 cases, 48 steps in 17 s — 4 pass**, `rc` = `0`, 4,080 B
`facc2c00…`; glass **23 cases, 232 steps in 378 s — 23 pass**, `rc` = `0`, 28,142 B `cdf5ba64…`.

The glass row needs the sentence that belongs to it, because an hour before that run the same case answered **22 pass,
1 FAIL**, `rc` = `1`, 28,261 B `b9975bd3…`, with `worst_ms` **142.7** against the 120 gate. The re-run, same installed
release, same executed steps, printed `worst 55.2 ms` in the same position and `11.27 ms drawing` beside it against
11.31. Both figures stay in the record and `docs/31` § 31.4 keeps the five-row table, because the pair is itself the
finding: **a gate on the maximum of the ~45 frames that draw in one 5 s window is not reproducible.** `docs/26` proved
that about a count — `ticks >= 100` answering 89 / 112 / 97 / 115 on one binary — and a maximum is the worse case of the
same instrument, since a count wanders a little and a maximum wanders completely. None of this proves the panel is fine
and none of it proves serial 42 regressed: the ~130 ms of uncounted time in the 142.7 sample happened, it is
intermittent, and it is still nameless (`docs/31` § 31.12). **The threshold was not moved** at that point, and the suite
was not being called green on a statistic that flips — it stayed red-or-green by chance, and the question went to the
Owner.

The ruling came back as "gate it on the percentile the histogram buckets already count, keep 120 out of it", and that is
now what the step does: `panel ${log} p90_ms <= 100`, ranked by the reader out of the seven counts the same block prints,
with 120 gone because a percentile can only be gated on a bound the app measures (`docs/31` §31.4 has the arithmetic, the
case's rename, and both costs of the change). Re-keyed and re-run at 10:02Z against the same installed 3,410,660 B panel:
**23 cases, 232 steps in 378 s — 23 pass**, `rc` = `0`, 28,725 B `1277c11e…`, whose gate line reads `p90_ms 100 <= 100`
beside `worst 54.9 ms … buckets 0/0/2/5/35/7/0` — the 142.7 ms frame is not being argued away, it is simply no longer the
thing a case is decided on.

Two rows are still the 2026-12-08 serial-40 record because they have not been re-run against 42: `startim1-boot`
(8 / 33) and `startim1-tailnet` (5 / 53), plus `startim1-net` (6 / 52) — whose installed-bytes claim is against
`staged/37`, which serial 42's one-member record does not touch. `docs/30` § 30.7 has the three radio runs and the two
needles.

The row that used to read *7 pass, 1 known-fail* was a published claim about the device, and it was wrong — not about
the hardware, about the instrument. The parked case was `run /bin/cat /init` followed by `out lucina-app-glass`, on the
grounds that `/init` does not name the panel and that supervision is therefore a shell loop started over SSH. But
`exec.rs:288` keeps the first **2,000 characters** of a command's output, and this handset's `/init` is 54,855 bytes with
the exec at line 855: the step could not have passed whatever `/init` said. `docs/11` § 11.5 printed the boot line —
`screen: lucina-app-glass --panel on /dev/fb0, three supervised tries, log in /data` — on 2026-12-05, the day the boot
partition was written on the owner's word; the panel has been `/init`'s child ever since. What is still not proven is
the part `docs/11` § 11.7 and `docs/14` § 14.6 name: a supervised **re-launch**, which needs a reboot, which needs
another `boot` write, which needs the owner naming that partition.

The case now asserts with `grep -c`, whose answer is one character wide, and reads 8 pass. Two lessons, both worth
keeping: **a `known-fail` is a claim about the device and has to be re-measured, not inherited** — a parked case that
can never pass is indistinguishable from a parked case that is quietly fixed; and an `out` assertion is bounded by the
capture, so a large file has to be asked a question rather than read into the suite.

## 19.6 How to run it

```sh
cargo test -p lucina-apptest            # 51 host tests (4 + 30 + 17), no handset needed

scripts/apptest.sh push --ssh <host> \
  --suite crates/lucina-apptest/suites/startim1-glass.suite
```

`scripts/apptest.sh` — in the port worktree, not committed here — builds the host and the armv7 image from the tree it
is standing in, probes the host one, and only then execs the verb, adding `--binary <the armv7 build it just made>` unless
the caller named one. For `push` it probes the armv7 image too, by executing it here under `qemu-arm` (a static musl
binary, so no sysroot is needed); that probe is skipped if the host has no `qemu-arm`, and the script says so out loud
rather than staying quiet about it. The written-out form is what it wraps:

```sh
CARGO_TARGET_DIR=<target> cargo build --release -p lucina-apptest \
  --target armv7-unknown-linux-musleabihf

lucina-apptest push --ssh <host> \
  --suite crates/lucina-apptest/suites/startim1-glass.suite \
  --binary <armv7 build>                # copies the runner + the suite, verifies both digests, runs it there
```

The reason the guard is a script outside the tool, rather than a version check inside it, is the last block of § 19.8:
the binary that would do the checking is the binary that is stale. Its probe is behavioural: `run /nonexistent.suite
--report <path>` must fail on the *missing file*, whereas a build that never learned the flag answers through `main.rs`'s
catch-all instead (``unknown option for `run` ``). Grepping a binary for the literal would prove the string was compiled
in, not that the verb accepts it. Note what the probe reads: `run`'s parser, while § 19.8's failure was `push` composing
a command without the flag. Those are the same fact because they arrived in the same commit — `4ff46e342` in the tool's own
tree, 2026-12-08 17:51:06, which added the option to the parser and the `--report` suffix to the composed command together
— so no build exists in which one has it and the other does not, and the parser answers for the composition.

What makes a stale binary reachable at all is the build directory, and the queue said so on the run that first used this
script: the host target directory is shared between the worktrees, so it holds whichever tree built last, and its name
does not say which.

```
bq: /home/nez/.cache/cargo-target/startim1-host was last built from
    /home/nez/Projects/.worktrees/LucinaOS/startim1-port: touched 1908 source files of
    /home/nez/Projects/.worktrees/LucinaOS/startim1-land so cargo rebuilds them from here
```

On 2026-12-11 that directory was holding a 908,072 B build of 2026-12-08 22:36, while this tree builds 916,712 B
`faae2162…`. The armv7 image came out at 966,176 B with the same full digest as the copy read back off the handset at
§ 19.8's 16:12 install (`26f7ff1c…`) — the build is reproducible, which is how a digest taken on a host file can be
evidence about a handset one.

Then: one push at a time, and redirect the run to a file rather than piping it through `tail`. A chained run behind a
pipe buffered everything, hit its own timeout, and the report was lost while the handset kept injecting events into a
phone nobody was watching — the remote runner survives a dropped `ssh`, so find it by its `/proc/*/exe` link and kill
that pid and no other.

## 19.7 Not claimed

* **A green `panel` row is not a smooth glass.** The two numeric cases are no longer parked: the 16:18Z run answers
  **23 pass with no `known-fail`**, and the gate line it prints, `p90_ms 100 <= 100`, is quoted in `docs/31` § 31.4. But
  that gate is a bound on a *count* of frames — coarse buckets, a window of 45 that drew — and the same line reports
  **38 of those 45 missing the 33 ms deadline** (the buckets say so: 31 + 7 + 0 frames at or past 33 ms). So the reading
  is verified (against a captured real block, in `tests/execute.rs`) and the threshold is met, and what neither proves
  is the page feeling right. § 19.4 is why this bullet used to read "no `panel` number is green on the handset yet"; it
  is kept because the reason it was written did not go away, only the parked rows did.
* **Every `fps` figure in `docs/14` through `docs/18` is a tick rate, not pictures a second.** The report divides its
  frame counter by uptime, and that counter advances on ticks that drew nothing (§ 19.4) — the block itself prints how
  many, *"2164/2700 frames did nothing at all"*. The A/B comparisons in those documents still hold, because the same
  instrument was on both sides of each one, but `29.7 fps` was never 29.7 images.
* **It tests what is installed, not what the eye sees.** `--preview` output is compared against the digests
  `docs/18` certified, which proves the renderer; nothing screenshots `/dev/fb0`, so a driver-level fault that leaves
  the app's own output intact is outside this tool.
* **One of the six shipped apps has no suite** (`lucina-shell`). The verbs to write it exist, and the boot suite already
  checks its bytes and its executability, but a suite of its own would have to launch it against `/dev/fb0` while the
  panel holds the glass, and a case that grabs the framebuffer spends part of the three supervised starts `/init` allows
  per boot. It is another lane's crate, so the reason for leaving it is stated rather than the gap quietly closed.
* **The refusals are a wall, not a sandbox.** They stop a typo in a text file from becoming a flash write. They do not
  stop a determined `run /bin/dd`, because the tool runs as root on a rooted handset; the honest description of that
  boundary is in § 19.2.
* **`lucina-apptest` never installs anything.** It does not write `/data/lucina/apps` — that is `docs/13`'s updater's
  job — and its own scratch is `/data/lucina/apptest`. It is therefore also not a member of a signed release, and the
  reason is its own nature rather than space: a program that executes whatever verb a text file names, as root, has no
  business being one of the things that survives on the handset. What that costs is stated anyway, since `/data` is the
  scarce thing here: the armv7 image is 966,176 B and `startim1-glass.suite` 40,051 B, so 983 KiB against the
  `space /data free >= 8192` the suite asks in its last case. `push --binary` puts it in the scratch directory, where it
  stays until a later push replaces it — and the suites' pins stay about the apps because of it: `startim1-glass.suite`
  reads `/data/lucina/update/staged/42/update-record` for the panel and `staged/36` for `lucina-notify`, and no suite in
  the directory says anything about the runner's own bytes — so a serial bump never has to re-pin the instrument.

## 19.8 What the later releases added here, and what they found in the tool

Five things happened to these files after § 19.5 was first written, and all five belong in this document because each
is a lesson about *instrumenting* a handset rather than about the feature under test.

**Two more suites, and one that failed for somebody else's reason.** `startim1-net.suite` (the reader, `docs/27`) and
`startim1-radio.suite` (the airplane tile, `docs/28`) joined the directory. Re-running the whole inventory against the
new glass — which is what § 19.5's table exists to make possible — produced the least guessable result in this project:
**the reader's TLS case answered `Network unreachable (os error 101)` on bytes that had passed that same case hours
earlier.** Nothing in the reader had moved. What had moved was the routing table: `ip link set wlan0 down` flushes every
route whose output device is `wlan0`, `up` re-creates only the connected-subnet one from the address the interface still
holds, and this handset's default route is static — added once by `scripts/startim1-wifi.sh`, with no DHCP client
anywhere in the stack to notice it is gone. The tile had cut the radio fourteen times that evening. So a suite named
after one feature was red because of a control in another one, and it stayed explicable only because the inventory was
run rather than trusted; `docs/28` § 28.3 is the finding and the fix. The general form: **a suite carries assumptions
about shared kernel state, and an unstated assumption gets blamed on whichever feature the file is named after.**

**A `known-fail` that was really a capture limit.** The boot row used to read *7 pass, 1 known-fail*, parked since
serial 19 on the grounds that `/init` does not name the panel and that supervision is a shell loop started over SSH — a
sentence `docs/19` published for four releases while `docs/11` § 11.5 printed the boot line
`screen: lucina-app-glass --panel on /dev/fb0, three supervised tries, log in /data`. The step was `run /bin/cat /init`
then `out lucina-app-glass`, and `exec.rs:288` keeps the first **2,000 characters** of a `run` step's output. This
handset's `/init` is 54,855 bytes with the exec at line 855, so the assertion could not have passed whatever `/init`
said: the cause was a cap in the instrument, the evidence was read as a fact about the device. Re-asserted with
`grep -c` — a bounded question whose whole answer is one character — the case passes, and the boot suite reads **8 cases,
33 steps in 0 s — 8 pass, nothing parked**. Two rules come out of it. A `known-fail` is a claim about the phone and has
to be re-measured, not inherited, because *a parked case that can never pass is indistinguishable from a parked case
that was quietly fixed*. And an assertion about a large file must be a question, not a read.

**A quoting trap on the `run` side.** The first rewrite of that very case dropped its quotes:

```
run /bin/busybox grep -c three supervised tries /init  exit 2 — /init:6
```

`grep` received the pattern `three` and three file arguments, printed the count for the one real file, errored on the two
invented ones and exited 2 — and the report renders a `run` step with its quotes removed, so the red line and the green
one look like the same command when you read the transcript back. The tokenizer lesson of `docs/28` § 28.6, from the
other direction: a
step is a list of arguments, not a shell line. `tokenize` (`suite.rs:636`) will not emit an apostrophe into a needle —
which is why the panel's wording in `docs/28` § 28.6 was rewritten to be testable — and it will not keep a space inside
an unquoted `run` argument.

**The same trap on the `push` side.** `docs/26` § 26.6 is where the rule lives: `run --report` mirrors the transcript
into a file on the handset and writes the tally's exit code beside it, and "`push` passes the flag" — so a session that
dies still leaves the part that happened. § 19.6 is the same rule from this side: one push at a time, redirect rather
than pipe. Both were written about a chain whose two ends were trusted, and the hole was in the middle: the host binary
composing the remote command line was an older build than the report behaviour, so what reached the handset was
`lucina-apptest run <suite>` with **no `--report` on it**. Two things say so, and neither is the binary — it was rebuilt
over itself five minutes later, so its strings are gone:

* the run's own stream reaches **17 of the suite's 23 case headers** and 200 s of explicit `wait` steps before it stops
  mid-case. A runner handed an option it does not know exits at once with ``unknown option for `run`: --report`` — that
  is what the parser did before the flag existed — so it was never handed the flag;
* nothing was written on the phone. Read back while that run was still going — the same probe answered the remote
  runner `ALIVE` — `/data/lucina/apptest/startim1-glass.report` was still the 09:04 red run's file: 28,261 B, mtime
  `2026-12-09 09:04:04`, unmoved seven hours later.

So the transcript lied by not changing, the local `ssh` came to an end at 16:12 with exit 143 while the far side kept
running, and with no report and no `rc` there was nothing to read back: the run could be neither reported nor refuted.
The surviving remote process is stopped the way § 19.6 gives — find it by its `/proc/*/exe` link and kill *that* pid and
no other (17596; TERM was enough), never `pkill`, because this phone has one panel worth not touching (pid 2321, still
the only one afterwards). A **stale host binary silently downgrades a documented recipe**, and the recipe still looks
like it ran. § 19.6 is the guard: build first, probe the flag, and only then let it compose a command.

**A `push --case` that could not name the suite's own cases.** Two case names in `startim1-glass.suite` contain an
apostrophe, and the filter check *refused* an apostrophe instead of escaping one, so the one-case recipe was unusable
for part of the file — and it refused **after** copying the program and the suite, which is what made it look like a
successful install followed by a mysterious no-op. Fixed by quoting the argument the POSIX way (close, escaped quote,
reopen) and leaving the check with its one real constraint: a control character, since the whole command travels to the
handset as a single `ssh` argument. Tested the way this section insists on being tested — the host test hands its own
quoted argument to a real `/bin/sh` and asserts one argument comes back byte for byte, with `*`, `-dash`, `$HOME` and a
backtick inside it — and then on the phone, where
`push --case "a tenth of a turn's frames still fit under the 100 ms bucket"` answered **1 case, 5 steps in 3 s —
1 pass**, `rc` = `0`.

What the re-install measured, with the runner at `26f7ff1c…` (966,176 B, on the phone as of 16:12 and sha256-verified
there) and the suite unchanged at `4bd69b0f…`: **23 cases, 232 steps in 378 s — 23 pass**, `rc` = `0`, report 28,718 B
`5573efad14f83b81bd3a9f68e8b7bf86e953558ea8f98eff180bdaa5643f06dd` read out of the phone's own file, `/data` 37,284 KiB
free. The panel binary did not move (`0ffa6882…`, the serial-42 `status` line printing `matches`), so the useful thing is
that the percentile case was read twice on those unchanged bytes — once inside this run, once in the filtered run above.
Inside the 23-case run it closed at `worst 59.6 ms`, 45 frames that drew, buckets `0/0/2/5/31/7/0`: **not one frame past
100 ms**, and `p90_ms 100` — the gate reports its bucket's bound, so 100 is what a window with a clean tail prints. The
one-case run at 16:19:00Z (which is also the run that overwrote that report; the phone holds 1,504 B `0ad7d7ce…` under
that name now, and `5573efad…` survives in the transcript read back during the run) answered the same case at
`worst 112.2 ms`, buckets `0/0/1/2/31/10/2`, **two frames past 100 ms**, `p90_ms 100` still green. That pair is § 31.4's
whole argument in two lines: a maximum that goes 59.6 → 112.2 between two runs of unchanged code while the percentile
says 100 both times. And the percentile is coarse in the direction that matters: with 46 frames that drew, the 90th rank
is the 42nd, and 46 − 2 = 44 frames sit inside `to 100`, so the rank stays there until a **fifth** frame crosses — the
gate is a bound on how many frames may be slow, not on how slow one may be. `docs/31` § 31.4 has the arithmetic. The
retired `worst_ms <= 120` would have passed both windows; the two gates' real disagreement is the seven windows in
§ 31.4, not these.

## 19.9 The two suites written after the table: what the instrument caught first

`startim1-timesync.suite` and `startim1-tailnet.suite` joined the directory on 2026-12-08 (`docs/29`), and they are
worth a section here because the rule § 19.8's lessons add up to — measure an instrument's limit before asserting past
it — was applied *before* those files ran, rather than being discovered in a transcript afterwards. The clock ran three
times against the same install and the tunnel four: the clock at
**4 cases, 48 steps in 17 s — 4 pass**, the tunnel at **5 cases, 53 steps in 20 s — 5 pass**, both `rc` = `0`.

**The capture limit was measured before it was written into a file.** § 19.8's second block describes the boot suite
parked for four releases on an assertion that could never have passed; the clock suite would have made the same mistake
in its very first draft, because `lucina-timesync` reports its work into the kernel log rather than into a file and the
natural step is `run /bin/busybox dmesg` then `out clock set from`. Measured on the handset at 23:25Z, before writing
it: `dmesg | grep -c lucina-timesync` answers **5**, `dmesg | head -c 2000 | grep -c lucina-timesync` answers **0** — the
ring buffer's first two thousand characters are boot noise, and the oldest surviving clock line sits at uptime
241,220 s. So that file has no `dmesg` step, and the clock is proved through its own `--once` door, whose entire output
is one line. A `known-fail` is a claim about the device; the corollary is that a *planned* assertion is one too, and the
cheap way to check it is to run the command by hand before putting it in a gate.

**A status field is not a wire.** The tunnel writes `/run/lucina/tailnet.json` with `control_connected` in it, and a
`true` there reads exactly like "reachable" — so the field was watched across a 130-second airplane window at
23:28–23:31Z: `operstate` went `down`, the routing table lost its `default via` line, and `control_connected` answered
`true` in all thirteen samples while `peer_count` never moved off 16. Only `last_error` reacted, and it reacted ten
seconds *after* the radio came back. Those are the app's own last known answers, refreshed on the app's own cadence.
The suite therefore asserts the fields that name a configuration (`"state":"running"`, `"hostname":"startim1"`,
`22=127.0.0.1:22`) and takes reachability from outside the phone — the `ssh` that returned the handset's clock and the
`ping -c 2` that answered `2 received`, both from the build host, plus the delivery of the run itself through the
tunnel under test. Generalised: **ask which side of the boundary the evidence is on.** A field written by the program
under test can prove what that program believes, never what the link does.

**Two of this handset's coreutils crash, and a crash prints nothing.** `busybox awk` segfaults (`docs/27` § 27.5), and
`busybox diff` does too — measured 23:38Z on two one-line files, exit **139**. Both suites were edited after they had
run, so "the steps in the repo are the steps that were measured" had to be proved on the phone, and the obvious proof —
a `diff` — returns an empty output followed by a crash notice, which reads like agreement. The identity is a digest
instead: `grep -v "^#" <suite> | sha256sum`, `be1fe741…` for the clock and `5966c03f…` for the tunnel, the same value on
the handset and on the build host. That points at a property worth demanding of a suite in general: the tunnel report
came out byte-identical across four runs (4,697 B, sha256 `3a833ab8…`) precisely because no step in it prints the wall
clock, so a release that changes one of those facts changes the digest, and a release that changes nothing cannot be
told apart from these runs. The fourth of them was started from a file whose header prose had just been corrected — a
sentence about how long the radio stayed down was wrong about the case it described — six seconds cut, six waiting for
the link back — which moved the *full-file* digest twice, to `a3b4681e…` and then to `944b0726…` when the paragraph was
re-flowed, and left the steps digest exactly where it was. Two digests, two different questions,
and only one of them is the gate. The clock report does print `/bin/date`, so its three digests differ: the difference
between a gate and a transcript.

Nothing was built, installed or flashed to write these two files, and the § 19.7 gap — `lucina-shell` — is deliberately
still there, for the reason now stated in it.
