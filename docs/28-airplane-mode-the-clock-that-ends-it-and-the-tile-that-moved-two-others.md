# 28 — Airplane mode, the clock that ends it, and the tile that moved two others (2026-12-08, 21:30 → 23:06)

`docs/27` ended with two honest gaps: a flashlight with no node behind it, and **airplane mode — unbuilt, not
blocked**. The Owner answered that with the requirement rather than the feature: *yes build airplane mode with the self
restoring timeout so the phone cant be left unreachable just for testing.* That order matters. The hard part of a radio
switch is not taking the link down; it is what happens if nothing brings it back — because the thing that comes back up
with it is the session you cut it from.

Nothing here writes a NAND partition. Everything is files under `/data/lucina` moved by `lucina-appupdate` (`docs/13`).

## 28.1 Four candidate levers, and the one that answers

Checked on the handset, not from a spec sheet or a dump:

| lever | on this device | verdict |
| --- | --- | --- |
| `/dev/rfkill` | not there | no kernel soft-switch to poke |
| `wpa_cli` / supplicant control | no client binary; `wpa_supplicant` runs with no `ctrl_interface` (and `docs/08` records the three ways a `ctrl_interface` line ends here, `chown[ctrl_interface]: Operation not permitted` among them) | not a door to reopen for a tile |
| the modem | `rmnet0`–`rmnet7` exist, every one of them reads down, and nothing in this tree drives the packet core | a tile here would be a control with nothing behind it — the flashlight's crime with a scarier label |
| `wlan0` | up, routes present, `operstate` follows the link flag | **this one, and it reverses** |

The reversibility was measured before it was trusted, from the cable while the air path carried nothing: **0.06 s** to
write both flags, `wlan0`'s route entries and its `operstate` going to `down`, and ssh answering **over the air 0.19 s
later** with `/system/bin/wpa_supplicant` (pid 496) never having stopped. The supplicant re-associates by itself, so the
tile does not have to nurse it back. What that measurement did **not** show — and what the first version of this
sentence claimed — is that the routes come back. Of `wlan0`'s two entries, one is re-created by the address and one is
not, and the one that is not is the default. § 28.3 is that half, and it was measured rather than noticed.

The mechanism for the flag is `/bin/busybox ip link set wlan0 down|up` — busybox by absolute path because `exec` in this
project has no shell and there is no bare `ip` on the device's `PATH`, and the power menu's reboot already names it the
same way.

Two supporting facts, both from the device: the USB interface is a **separate path** from the radio, which is the
precondition for testing this at all: while case 1 of the suite held the link down, `ssh` to the handset over the air produced
nothing inside 60 s and the same shell over the cable kept answering, so the run completed every step with `wlan0` asserted
`down` in the middle; and `/proc/net/route` encodes addresses as **little-endian
hex**, so a `grep` for a dotted quad finds nothing in a table that is actively routing it — which is how a reading of
that file was used once this session to argue a route was missing when it was there.

`lucina-watchd` is not running on this handset, but its rule still set the margin: `counts_alive(link_alive,
peer_answers, standby)` allows **600 s** before a network is called dead. A 120 s window is five times inside it, so the
tile can never be mistaken for a handset that has lost its network.

## 28.2 The countdown, precisely

`crates/lucina-app-glass/src/radio.rs` is the whole mechanism, and it has one promise in it: **this control cannot
leave the handset unreachable.**

- `RESTORE_AFTER = 120` (`radio.rs:31`), counted in **wall** seconds — not the stage's `Secs`, which is monotonic from
  process start. The deadline has to survive the process that set it.
- `MARK = /run/lucina/airplane-until` (`radio.rs:34`), holding the absolute unix second at which the link goes back.
  `/run/lucina` is tmpfs, so a reboot clears the mark — and a reboot raises the link by itself, so a mark that
  outlived one would be an airplane mode nobody asked for.
- On startup (`radio.rs:86`) the panel reads the mark: nothing there → nothing owed; a future deadline → inherit it and
  draw the countdown; a deadline **already past** → the panel owes the radio an `up` and says so in the log before it
  does anything else. A mark it cannot parse is treated as no mark, because the safe reading of garbage is *radio on*.
- An inherited deadline is clamped to `min(at, now + RESTORE_AFTER)`. A hand-written mark, or one left by a future
  build with a longer window, cannot become a longer outage than this build is willing to explain.
- The mark is written before the countdown is shown and removed after the link is back, and the failure is returned
  rather than swallowed: if the write fails, the log says so and **the deadline is armed anyway**. A countdown that
  cannot be persisted still fires in this process; a countdown that is never armed is what strands a phone.
- `apply` (`radio.rs:165`) does not claim success from an exit status. It reads
  `/sys/class/net/wlan0/operstate` (`radio.rs:36`) afterwards and prints what the kernel says, so the line is an
  observation and not an intention:

  ```
  panel: radio cut by the Airplane tile: wlan0 down, the kernel says down, back in 120 s
  ```

- The watchdog sits in the once-a-second latch that already carries the battery and the clock (`panel.rs:578`), so a
  countdown with no finger anywhere on the glass is driven by the same tick as the rest of the panel. Three log
  wordings keep the actor separate — *by the Airplane tile*, *by its own deadline*, *on the way in* — because a test has
  to be able to blame the right one.

The tile needs no confirmation press, unlike Reboot. That asymmetry is deliberate: the worst a wrong press can do is 120
seconds of radio off, which ends by itself, whereas the worst a wrong reboot can do is a handset in a boot nobody is
watching. So the second press moved out of the security model and into the log.

## 28.3 The half the first green run did not measure

The suite went green twice and both times the phone was, in the Owner's word, `unreachable`. The claim the tile makes is
*the phone cannot be left unreachable*, and the steps that certified it asked about `operstate` and about the presence
of `wlan0` lines in the routing table. Neither is reachability.

**How it surfaced.** Not by reading the code: by re-running the *other* suites against the new release, which is what an
inventory is for. `startim1-net.suite`'s wire case — the reader fetching a page over TLS — answered

```
Network unreachable (os error 101)
```

and the reader's bytes had not changed since that suite last passed. What had changed is that the airplane tile had been
used on this handset several times that evening, and the default route had gone out with the last `wlan0 down`. The
report that carried that answer was overwritten by the re-run in § 28.6 before this document could cite its digest, so
what survives is the sentence as recorded in the suite's own header — `docs/19` § 19.6's rule caught me a third time,
and the reason that header now quotes a failing run as carefully as a passing one.

**Why.** `ip link set wlan0 down` drops every route that lives on that interface, and `up` re-creates only the
connected-subnet route, from the address the interface still holds. The default line on this handset is static:
`scripts/startim1-wifi.sh:74` adds it once, over the cable, at boot (`route add default gw`), and there is no DHCP
client anywhere in this stack to notice that it is missing. So a tile that restores the link restores an address, a
subnet, and nowhere to send a packet that is not on it. The proof that this is a *reachable vs off-subnet* distinction
and not a pedantic one: ssh over the air worked the whole time this session was being written, because the session is
born on the LAN.

**Test first.** The route and the ping went into `startim1-radio.suite` as steps before any code changed, and the file
was run against the release that was already on the phone — serial 39, the same bytes that had passed it 25 minutes
earlier:

```
startim1-radio: 2 cases, 57 steps in 167 s -- 0 pass, 2 FAIL
  FAIL out default via  the output does not hold `default via`; it was: <subnet>/24 dev wlan0 scope link  src <handset>
  FAIL out default via  …
  FAIL out 1 packets received  the output does not hold `1 packets received`; it was: PING 1.1.1.1 (1.1.1.1): 56 data bytes
```

Three give-back paths — the tile, the deadline, and the second press — and not one of them left a default route behind.
The green run had not been wrong about the link; it had been silent about the route, and silence reads as agreement
until somebody asks.

**The fix.** Two requests instead of one, and the order is the whole of it:

- `prepare` (`radio.rs:95`) reads the gateway **before** the link goes. Read afterwards, it is a gateway that was never
  there. `Radio` carries it (`radio.rs:68`, `with_gateway` at `:88`) and `commit` (`radio.rs:143`) writes it into the
  mark beside the deadline (`radio.rs:186`), so
  the panel that has to put the route back does not have to be the panel that took it.
- `read_mark` (`radio.rs:172`) reads `"<until> <gateway|->"` and tolerates the one-number form the previous release
  wrote: an upgrade mid-airplane keeps its deadline and simply has no gateway to promise, which the panel says out loud
  instead of leaving the handset subnet-only in silence.
- `gateway_in` / `has_default_in` / `from_le_hex` (`radio.rs:254`, `:267`, `:274`) decode `/proc/net/route` — the
  kernel's own table, little-endian hex, so `01B2A8C0` is the quad `ip route` prints — rather than parsing the sentence
  `ip route` renders. The number that goes back has to be the number that was there, and a column layout is a nicety
  where a file format is a contract.
- `restore_gateway` (`radio.rs:299`) runs `ip route add default via <gw> dev wlan0` and then **re-reads the table**:
  exit status is not believed, same rule as `apply`. `has_default` (`radio.rs:289`) is checked first, because adding a
  route the kernel already has is a refusal, and a refusal in a log the Owner reads is a defect even when nothing is
  wrong.
- `move_radio` (`panel.rs:1324`) is where the two are sequenced — link, then route — and what the panel prints is one
  sentence with both facts in it:

  ```
  panel: radio given back by the Airplane tile: wlan0 up, the kernel says up, default via <gateway> is back
  ```

  The gateway in that line is the AP's, not the handset's identity, so no suite step quotes it: the assertion is the
  clause `the kernel says up, default via`, which a *refused* restore cannot produce (its words are
  `ip route add default via …` on a line of their own) and which no other panel message contains.

`RESTORE_AFTER` did not move: 120 s is still five times inside `lucina-watchd`'s 600 s, and the window is what the tile
promises, not what the route needs.

**Measured again.** Serial 40 is that code (§ 28.5 for the digests: 3,409,408 B, `f551de43…`, on the flash at
22:52:48Z), and the same file — one step added per give-back, plus the packet — answers **2 cases, 59 steps in
167 s — 2 pass**, `rc` = `0`, read off the handset in § 28.6. The last two steps of case 1 are `ping -c 1 -W 3` to a
public address and the needle `1 packets received`: a packet that left the handset and came back, with nobody having
typed a route command since the tile took the link down. Which route commands a hand did type, and when, is answered by
the panel's own log rather than by memory: its first two give-backs admit there was no gateway to restore, its six later
ones say `default via <gateway> is back`, and the hand-written repair sits in exactly one of those gaps — the one the
interrupted run below left open.

**The demonstration nobody scheduled.** Between the failing run and the passing one, a run was stopped on purpose while
the radio was down. What was stopped was my side of it: the local transcript ends 245 bytes into case 1, last written at
22:53:28Z — a killed stream, which is the defect `docs/19` § 19.6 warns about and § 28.7 of this document states in
full: a stream that dies mid-case is not a result. The handset kept its half of
the window, and what it left behind is the evidence: the mark on tmpfs read `1796770545 -` — a deadline of 22:55:45Z and
a `-` where the gateway should be, because at that moment the handset genuinely had no default route to record — and 120
seconds later `panel.log` said

```
panel: radio given back by its own deadline: wlan0 up, the kernel says up
panel: radio given back by its own deadline: no gateway was recorded before wlan0 was cut, so the default route is still missing
```

`operstate` was `up` and the mark was gone, which is the promise kept under the worst condition it was designed for: the
thing watching the phone died mid-window, and the phone did not notice. The second line is the new branch refusing to
claim a route it never saw — a tile that printed `default via` there would have been lying, and no step reading the
table from outside could tell the difference. The route went back over the cable the way the bring-up puts it back, and
the green runs followed.

## 28.4 The tile, and the two that moved

The power menu in `docs/27` was three tiles. It is now four, in risk order: **Screen**, **Airplane**, **Reboot**,
**Cancel**. The new one went *between* Screen and Reboot rather than at the bottom, which moved the two below it down a
row — `POWER_CARD` (`stage.rs:254`) grew from 224 dp to 280 dp and now ends at dp 448, still clear of the dock — so
`startim1-glass.suite` taps the reboot and cancel tiles at different raw coordinates than it did, and the host test's
`tile(1)` answers `SheetAct::Airplane` where it answered `ArmReboot`. A tile inserted where the geometry has to notice
is a tile the tests cannot silently keep describing: **a claim that does not move when the geometry moves was never
measuring the geometry.**

The tile draws its own state (`stage.rs:1099`, wording from `radio::words` at `radio.rs:153`): before a press it says
`cut for 120 s`, after one it counts down `back in 87 s`, and `stage.rs:712` (`sync_radio`) keeps that number honest
against the deadline rather than against the clock face.

Checked visually **without touching the LCD**: `lucina-app-glass --preview out.png 480x800 0 360 1 power` renders the
sheet headless (the slots are `WxH`, `screen`, `design_w`, `slide`, `sheet` — `main.rs:14`). The render shows four rows inside
the card — Screen *off now*, Airplane *cut for 120 s*, Reboot *confirm*, Cancel *back to the page* — ending 22 dp clear of the
dock (`POWER_CARD` ends at dp 448, the dock starts at 470). It was rendered twice — once with the binary already on the path,
once after rebuilding from the tree the bundle was signed from — and both to sha256
`66357b58d4c40c00f758245218aa4b8c9ed75e7c565c077eae91286b33c4cd0d`, so the picture is the shipped source's and not an older
build's. It also puts § 28.8's gap in plain sight: the
status bar above a sheet that says the radio is cut still draws the Wi-Fi and signal bars. No framebuffer capture was taken for
this: opening `/dev/fb0` costs this vendor panel a power cycle, and `docs/12` establishes the headless route as the way to look
at the glass without touching it.

## 28.5 Three installs, because the edits kept landing after the previous one went on

Serial 38 carried the radio; then `radio::words()` moved the countdown phrasing out of the drawer so the host test could
assert it without drawing a frame, and the `--preview [sheet]` argument went in. A release whose bytes are not the bytes
in the tree is what the drift guard of `docs/27` exists to catch — the record claims the bytes, the flash has to hash
to them — so serial 39 shipped the same feature again. Then § 28.3 happened, and serial 40 shipped the route. All three
arrived through `lucina-appupdate make` + `push --install`, and each was re-checked in the two-move shape `docs/27`
established — the record claims the bytes, the flash hashes to them:

| release | bundle | glass on the flash | its staged record | record size, `file` lines |
| --- | --- | --- | --- | --- |
| 38 | `diana-38.star1` `2feb3e6d…` | 3,395,828 B `f94aa703…` | `staged/38/update-record` `0646cb1b…` | 316 B, 1 |
| 39 | `diana-39.star1` `2307f23e…` | 3,396,624 B `12d750b0…` | `staged/39/update-record` `88f80c98…` | 316 B, 1 |
| 40 | `diana-40.star1` `1b78d09b…` | 3,409,408 B `f551de43…` | `staged/40/update-record` `a6bcefc9…` | 316 B, 1 |

The 12,784-byte growth from 39 to 40 is the whole of § 28.3: a table decoder, a mark with a second field, and a sentence
that says which door the route came back through.

The state file after 40, verbatim: `serial 40`, `version 2026.12.08-40`, `date 2026-12-08T22:52:48Z`, `from 39`,
`key 1917f5ee6197c1fd`, `file lucina-app-glass 3409408 f551de43…`. `status` answers `installed serial 40 version
2026.12.08-40 date 2026-12-08T22:52:48Z`, `previous serial 39 (bytes claimed by apps/previous)`, `rollback: serial 39
restorable from apps/previous`, `staged serials: 19 23 24 25 26 27 28 29 30 35 36 37 38 39 40`, and — beside the one
member — `lucina-app-glass 3409408 f551de43… matches`. `rollback --check` answers `would restore lucina-app-glass from
apps/previous` and `rollback to serial 39 is proven: 1 file(s)`.

For 39 the same two doors were quoted from an older shape: `rollback --check` printed what `install.rs:773` builds from
whichever places actually hash to the record, joined by `and` — which is why the mixed two-door answer in `docs/27` was
correct *then*.

This is the delta rule from `docs/27` §27.4 arriving from the other direction: 37's record named the reader and so the
state file stopped naming the screen; 39's names the screen and so the state file stopped naming the reader. Both
suites had to move a claim off the state file onto the record that actually signed it — **the second time in four
releases**, which is the argument for pinning records rather than the state file.

After an install the panel is restarted by the updater, and its fds 1 and 2 were confirmed on
`/data/lucina/logs/panel.log` — checked by reading `/proc/*/comm`, which truncates at 15 characters, so a search for
`lucina-app-glass` in `comm` finds nothing and `lucina-app-glas*` finds the process. `docs/26`'s blinded-log defect is
only ever caught by looking at the fds, not at the process list. For 40 the running panel is pid 12017 —
`/data/lucina/apps/lucina-app-glass --panel /dev/fb0` — and it is the post-install generation, not a survivor of the
one being replaced: its `/proc/12017/stat` start time, measured against `/proc/uptime` in the same read, puts it at
22:52:57Z, nine seconds after the date the state file carries for the install.

## 28.6 The suite: the phone came back with nobody watching

`crates/lucina-apptest/suites/startim1-radio.suite`, 167 lines, 2 cases — a separate file because its first case takes
`wlan0` down while every other suite in that directory reaches the handset over the air; pushed to the air address it
would die mid-case and leave a transcript of a run that never finished, and **a truncated transcript is not a result**
(`docs/27` §27.6). It is pushed to the cable address instead.

Two reports, eleven minutes apart, on a file that had grown. Both are quoted because the first one is the reason the
second exists.

Against serial 39, after the route and ping steps had been added to the file (§ 28.3): **2 cases, 57 steps in 167 s —
0 pass, 2 FAIL**, `rc` = `1`. The handset's report was overwritten by the next run before this file could cite its
digest, which is the loss `docs/19` exists to prevent: a report the runner leaves on the phone is the result, and a
transcript in a pipe is not. What survives here is the transcript on the build host
(5,801 B, sha256 `7eb2112b…`) and the three lines it fails on. Against serial 40, the release that puts the route back:

```
startim1-radio: 2 cases, 59 steps in 167 s -- 2 pass
```

read out of `/data/lucina/apptest/startim1-radio.report` (5,493 B, sha256
`56565e823c3c1268bb57d0342c7f0d5c1872a457d3a00ef4b78bf178573ba87f`) and its `.rc` = `0` on the handset, with no FAIL line
in either.

Case 1 (41 steps) is the feature in order: press → `radio cut by the Airplane tile` and `back in 120 s` in the panel
log, `operstate` `down`, and the routing table losing every `wlan0` line — that is the difference between a link that is
down and a flag that was written — and losing `default via` with them; press again → `given back by the Airplane tile`,
`operstate` `up`, the subnet line back, and `default via` back in the table *and* in the panel's own sentence. Press a
third time, and then **130 s in which nothing touches the glass** — no touch step, no host write, no second session —
followed by `radio given back by its own deadline`, `operstate` `up`, the same two clauses, and the packet. 130 s is the
window plus the once-a-second latch plus ten seconds of margin. If the panel needed a finger, or a typed route, that
step is where the suite would say so — in the dark, on a phone that would otherwise have stayed subnet-only.

Case 2 (18 steps) pins the half that a screenshot cannot show: `file /run/lucina/airplane-until exists` while the link is
down, and `absent` after the restore — with `out-not default via` between them and `out default via` after. The file's
contents are not a step (a size or a gateway would pin whoever's access point the test ran under); they are asserted on
the build host, where the two-field form `"<until> <gateway|->"` and the one-number form left by the release before it
are both read back, and where the interrupted run in § 28.3 supplied the real thing: a mark reading `1796770545 -`, a
deadline and no gateway to promise.

The four lines that run left in the panel log are the whole story of the tile — and the two clauses after `the kernel
says up` are the difference between this release's answer and the last one's:

```
panel: radio cut by the Airplane tile: wlan0 down, the kernel says down, back in 120 s
panel: radio given back by the Airplane tile: wlan0 up, the kernel says up, default via <gateway> is back
panel: radio cut by the Airplane tile: wlan0 down, the kernel says down, back in 120 s
panel: radio given back by its own deadline: wlan0 up, the kernel says up, default via <gateway> is back
```

The gateway is written as `<gateway>` here for the same reason the suite does not quote it: it belongs to whoever's
access point this is, and it is not part of any claim this document makes.

Two constraints from the suite language (`docs/19`) and the quoting story of `docs/27` § 27.3 shaped the wording, and
both are worth knowing because they look like style:

- The needle `radio cut by the sheet's Airplane tile` is **unmatchable by construction** — `tokenize`
  (`crates/lucina-apptest/src/suite.rs:636`) treats `'` and `"` as delimiters and never emits one, so an apostrophe can
  survive in a panel log and still be impossible for a `log … contains` step to quote. The message was rewritten so it
  can be tested: *cut by the Airplane tile*. The English is worse for it; being provable is worth that.
- The runner's `WRITABLE` list covers `/data/`, the two lamp trees and `/run/lucina/`, so the mark can be read
  (`exists` / `absent`) but not written by a case. That is right for a test of a control: a suite that could write the
  deadline could pass with a panel that ignored the file.

What the suite deliberately does **not** do: kill the panel mid-airplane to prove a restarted panel honours the mark.
`init.sh` gives the panel three supervised tries per boot, so a case that spends one every run is a case that can run
the budget out on a phone someone is holding. That half is host-tested — the same test file covers an inherited mark, a
fallen deadline (owed an `up` at once), a corrupt mark (read as *no mark*), and a 9,999,999-second mark clamped to 120 —
and it was measured once by hand on the handset, which is stated as a hand measurement rather than made a gate.

## 28.7 The defect the run caught in the reporting tool

The report printed `case …: 31 steps, 300 s` under a suite total of `167 s`. The case header was printing
`case.timeout_secs` — a **limit** — in the position and format the eye reads as a duration. Nothing else in the file was
wrong, which is why it survived until a run whose cases had deliberately different limits put the two numbers a screen
apart. `crates/lucina-apptest/src/run.rs:100` prints `timeout 300 s` now, so the word says what the number is.

It is the same shape this project keeps being told about — the cause was X, the cited evidence shows Y — arriving in
this lane's own tooling rather than in a claim about the hardware, and caught by a run rather than by a reader.

## 28.8 Still not here

- **A status-bar glyph — the row was wrong, and it is built now.** Where the bullet used to say this had to be
  "a `screen.rs` change and not a panel one", that guess was the defect this project keeps being told about: the cause
  was a real constraint (the mark must obey the idle and blanking rules of `docs/15` and `docs/16`), and the evidence I
  cited for the *location* was nothing at all — I had not looked for a box that could carry it. The change turned out to
  be exactly the panel's own: a band box tracked in `regions.rs`, painted in `stage.rs`, fed from the same
  `radio::left()` reading that arms the tile, with no `screen.rs` edit and no new asset (`docs/30`). The half of the old
  sentence that was about the *glass* was right and is still true: a dark screen shows nothing, because `panel.rs:930`
  returns from the compose loop while the idle rule holds the panel down. So the honest claim about the mark is *shown
  on wake*, and nothing in the suite contradicts it: the cases here write `screen-off 0` at their top precisely so the
  glass stays lit while taps are being injected, and `panel.rs`'s own dark-tick log line is read from the source, not
  asserted by a step — `docs/30` § 30.8 states which of its claims are pixel measurements and which are not.
- **Cellular.** `rmnet` and the QMI UIM path are still the `docs/16` gap. Airplane mode on this handset means the
  Wi-Fi radio. Calling it anything else on the glass would be the flashlight's crime again; the label belongs to the
  driver, not to a tile.
- **The tile restores a route; it does not invent one.** If the handset had no default before the cut — bring-up never
  run, or a link flap that predates this release — then `prepare` records nothing, the mark holds its `-`, and the panel
  says the route is still missing rather than guessing a gateway. Deciding a default belongs to
  `scripts/startim1-wifi.sh`, not to a tile, so the repair path is unchanged: cable in, run the script. § 28.3's
  interrupted run is exactly this branch, and it is the one case where the tile cannot make the phone reachable.
- **A second default is unhandled.** `has_default` gates the add, so the panel never fights the kernel over a route that
  is already there — which also means that if something else ever installs a default through another door, the tile
  leaves it alone rather than arbitrating. Not tested, because nothing on this handset creates one.
- **The tailnet goes down with `wlan0`**, because it runs over it. Correct for an airplane tile, wrong for anyone who
  wants a remote wake — and the answer to that is the cable, not a longer countdown.
