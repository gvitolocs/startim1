# 29 — The clock and the tunnel: the two shipped apps nobody had tested (2026-12-08, 23:22 → 23:53)

`docs/19` § 19.7 had carried the same honest sentence since the suite inventory was first written: three of the six
shipped apps have no suite — `lucina-shell`, `lucina-tailnet`, `lucina-timesync`. Two of them are the two that matter
most for a phone you administer from a distance: the thing that sets its clock, and the thing you ssh through. This
section writes those two suites, runs the clock three times and the tunnel four on the handset, and reports five things
that turned out not to be true.

Nothing here writes a NAND partition, and nothing here was built: a suite is a file the runner on the phone reads, and
the build queue was holding every long job in its quiet window while this was done. That is the whole reason these two
were the next job — `docs/19`'s open list, no compile, no flash.

## 29.1 The instrument gets checked first, and it fails immediately

The natural first draft of a timesync suite has a step like this in it:

```
run /bin/busybox dmesg
out clock set from
```

because `lucina-timesync` reports its work into the kernel log (`/dev/kmsg`, `crates/lucina-timesync/src/main.rs:164`)
and not into a file on `/data`. That step can never pass, and it fails for a reason that has nothing to do with the
phone. The runner keeps the first **2,000 characters** of a command's output (`crates/lucina-apptest/src/exec.rs:288`),
and a kernel ring buffer puts the boot messages first: measured on the handset at 23:25Z,
`dmesg | grep -c lucina-timesync` answers **5**, `dmesg | head -c 2000 | grep -c lucina-timesync` answers **0**, and the
oldest surviving timesync line carries uptime 241220 s — nearly three days. So the file was written without that step,
and the clock gets proved by running the program's own `--once` door, whose entire output is one line.

This is the same defect `docs/19` § 19.8 records for the boot suite, caught here *before* the file existed rather than
ten releases after it. The rule generalises to whichever tool you reach for: if a step can only pass when the answer
happens to be near the front of a big file, the step is not measuring the phone.

## 29.2 `startim1-timesync.suite`: four cases, forty-eight steps

`crates/lucina-apptest/suites/startim1-timesync.suite`. Run three times over the cable against the release on the phone
now — 23:35:19Z, 23:37:21Z, 23:40:03Z — and each time: **4 cases, 48 steps in 17 s — 4 pass**, `rc` = `0`. The three
reports are 4,080 B with digests `f3430ad9…`, `683d22db…`, `1169cc37…`: three digests for three identical runs, because
a timesync report prints the handset's own `/bin/date` and is therefore a transcript of a moment rather than an
artifact. What is pinned:

| case | the claim |
| --- | --- |
| one clock service, and the wall says this year | `alive` and `only /data/lucina/apps/lucina-timesync` — /init line 775 (`setsid "$tsbin"`) starts exactly one, and two daemons stepping one clock is a clock that jumps. `/bin/date` contains `2026`: this handset's kernel starts in 2012, because nothing drives its PMIC RTC, so the year is the whole claim that a sync completed. |
| one round over the wire names the server that answered | `--once` → rc 0 → `clock set from <gateway>:123`, twice, the second one with `moved by 0 s` — an offset the daemon actually measured, not a value it hoped for. |
| the bytes on the glass are these, and no release record claims them | 353,028 B, sha256 `30923ca0…`, mode 755 — and `grep -c lucina-timesync` in the newest staged record answers `0` with exit 1. |
| with no route there is no sync, and the tile's give-back brings it back | see § 29.3 |

The last row is the reason this file landed in the same release as the airplane tile.

## 29.3 The route's second victim, measured from the consumer's side

`docs/28` records what the first green airplane-mode run failed to measure: the tile brought `wlan0` back up and left
the default route gone, because `ip link set wlan0 down` flushes every route on the interface and this stack has no
DHCP client to notice. The Owner's word for that state was `unreachable`. Here is what it cost an app that never
appears in that story:

```
  ok   file /sys/class/net/wlan0/operstate equals down  ... says `down`
  ok   run /bin/busybox ip route  exit 0 — <the cable's subnet> dev usb0 scope link  src <handset-over-the-cable>
  ok   out-not default via  the output does not hold `default via`
  ok   run /data/lucina/apps/lucina-timesync --once  exit 1 — (no output)
```

then one press on the same tile, and:

```
  ok   file /sys/class/net/wlan0/operstate equals up  ... says `up`
  ok   out default via  the output holds `default via`
  ok   run /data/lucina/apps/lucina-timesync --once  exit 0 — lucina-timesync: clock set from <gateway>:123, moved by 0 s
```

`gateways()` (`main.rs:127`) walks `/proc/net/route` for a line whose destination field is zero, and `round()`
(`main.rs:145-148`) returns **before** trying a public server when it finds none — and the public servers need DNS,
which needs the same route. So a link that came back without its route left the clock service silent and stopped, and
the correct behaviour under a cut is the silence and exit code above. This case is not a complaint about timesync; it
is the proof that `docs/28`'s fix was worth having, measured by the second app that depends on it.

## 29.4 `startim1-tailnet.suite`: the tunnel, tested from inside and from outside

`crates/lucina-apptest/suites/startim1-tailnet.suite`. Run four times — 23:35:41Z, 23:37:30Z, 23:40:35Z, 23:51:38Z —
each: **5 cases, 53 steps in 20 s — 5 pass**, `rc` = `0`, no FAIL line, 4,697 B, sha256 `3a833ab8…` — the *same digest
all four times*, because nothing in this report depends on the wall clock. A gate whose output is byte-identical across
runs is the thing a release can be compared against, and § 29.6 records what the fourth run proved about the file.

The suite file reached the handset through the tunnel it tests, which is the only interesting part of its delivery:
`lucina-tailnet` runs `--bridge 22=127.0.0.1:22`, and that bridge is what turns `ssh root@<handset-over-the-tunnel>`
into a local dial to sshd. Measured from the build host at 23:27:50Z: ssh over that address returned the phone's clock,
and `ping -c 2` on it answered `2 received` in 4.082 / 12.032 / 19.982 ms. Each run was started there with `setsid` and
read back over the cable, because case 5 holds the radio down for six seconds and waits another six for the kernel to
say `up` — and a stream that dies mid-case is not a result, the report on the phone is.

What the file asserts, and what it deliberately does not:

| case | the claim |
| --- | --- |
| the tunnel is up, one instance, and says so about itself | `alive`, `only`, `/run/lucina/tailnet.json` mode **600** holding `"state":"running"`, `"hostname":"startim1"`, and the `22=127.0.0.1:22` bridge |
| the node key is on the data area, private, and not in RAM | `/data/lucina/state/tsnx.state` exists at mode 600, and `/tmp/tsnx.state` and `/run/lucina/tsnx.state` do not exist; the program is 4,126,732 B at sha256 `9789b8ee…` |
| the bridge has something to bridge to, and the names it writes have no reader | `/proc/net/tcp` holds exactly one `00000000:0016 00000000:0000 0A` (sshd, LISTEN); `/run/lucina/tailnet-hosts` exists at mode 600 and says who wrote it — while `/etc/hosts` is absent and `/etc/resolv.conf` names the router |
| what the tunnel is, from the inside | no tunnel netdev in `/sys/class/net` (it names `ip6tnl0 lo rmnet0…rmnet7 sit0 usb0 wlan0` and nothing else), and `ip route get 100.64.0.1` answers `dev wlan0` |
| the tunnel survives an airplane window | `alive` with `operstate` down, `only` again after the give-back |

It does **not** assert `control_connected`. That field was watched across a whole 130-second airplane window at
23:28–23:31Z — the radio down, the table missing its default line — and it read `true` in all thirteen samples, with
`peer_count` fixed at 16. The only field that reacted was `last_error`, and it reacted late: unchanged during the cut,
changed to a DERP complaint ten seconds *after* the radio came back. `control_connected` is the app's last known answer
refreshed on its own cadence, not a wire test, and a suite that read it as reachability would be claiming X from
evidence of Y. The reachability evidence is the ssh and the ping above, both taken from outside the phone.

The field then lied in the other direction, which is the better argument for leaving it out. At 23:50:03Z — ten minutes
after the last run finished, with the glass asleep and nobody touching the phone — `ssh root@<handset-over-the-tunnel>`
hit its 8-second connect timeout, while the same handset answered on both the air address and the cable address in the
same second and `/run/lucina/tailnet.json` — read thirteen seconds later — said `control_connected: true` with
`last_error` naming `DERP region 4: DERP connection silent`. Three attempts twenty seconds apart all succeeded from
23:50:20Z. So an inbound session can fail while the status file says the node is connected, and the only bound on such
a window is the distance between two probes: seventeen seconds here, its start and its end unobserved. The failure is
the DERP path going quiet rather than the tunnel coming down. For a phone whose whole point is that a test control
cannot lock the Owner out, that is a gap worth naming: the tunnel is *usually* there, `wlan0` and `sshd` and the bridge
are what the suite can pin, and the only claim that survives is the one measured from outside at the moment it is
needed.

## 29.5 Five things that turned out to be gaps

1. **Two services log to RAM.** /init line 806 is `setsid "$tnbin" "$@" > /tmp/tailnet.log 2>&1 < /dev/null &` and
   line 772 redirects the boot time-sync round to `/tmp/timesync.out`. `/tmp` on this handset is the ramdisk root,
   rebuilt from the boot image at every start, so the record is erased by exactly the reboot that would need it.
   Measured 23:34Z: `/tmp/tailnet.log` is **288,477 B** and its mtime was a minute old; `/tmp/timesync.out` is 72 B
   dated 2026-12-05 23:52 — three boots of history nobody can show. The panel escaped this when its log moved to
   `/data/lucina/logs/panel.log` (`docs/11`), and the boot suite asserts that move. The same change for these two apps
   is one line each in `boot/startim1/init.sh`, which lives inside the boot image — and this project does not write a
   partition on an inference. It is listed here rather than asserted as a passing step, because freezing today's
   limitation into a green check is how a gap becomes a contract.
2. **Only inbound works.** Every path *into* the phone over the tunnel answered at the moments measured; a program
   running *on* the phone cannot originate into it. At 23:26Z a ping from the handset to a peer's tailnet address
   returned `100% packet loss` while
   the same peer answered `2 received` from the build host at 4 ms, and the reason is on the surface: `ip route get`
   sends anything in `100.64.0.0/10` out `wlan0` to the gateway, `/proc/net/route` has no tunnel line, and `ip rule`
   is the bare three. Remote administration — the reason the app is on the handset — works when the tunnel is awake:
   § 29.4's 23:50:03Z attempt got nothing, and gap 5 below is that one. An app on the phone reaching a peer does not,
   at any moment.
3. **The tunnel's DNS names have no reader.** `/run/lucina/tailnet-hosts` is written with seventeen names, and nothing
   consumes it: no `/etc/hosts` exists and the resolver points at the router. One measured symptom: a peer's `.ts.net`
   name resolved at 23:26Z to a **public** address (19.6 ms, not the tunnel's 4 ms), and the phone's own tailnet name
   did not resolve at all (`ping: bad address`).
4. **Two of the six shipped apps are outside release management.** No staged update record from 19 through 40 names
   `lucina-timesync` or `lucina-tailnet`; both binaries on the handset are dated 2026-12-05 and were installed by hand.
   An update can fix the glass and the apps a glass release carries, and cannot fix the clock service or the tunnel.
   That is a hole in "we push the update and it gets installed", and both new suites say so inside the byte-pin case
   instead of citing a record that does not exist.
5. **The tunnel can be deaf while reporting itself connected.** § 29.4's 23:50:03Z timeout is not a hypothetical
   failure mode, and it was not the radio: ssh to the same handset answered on the air address and on the cable in
   that same second, `/run/lucina/tailnet.json` read `control_connected: true` thirteen seconds later,
   `/proc/554/exe` still pointed at `/data/lucina/apps/lucina-tailnet`, and the link read `up` with its default route
   when the table was checked after the probe recovered — with nothing touching the airplane tile between the third
   run's end at 23:40Z and that failure. A phone that is administered from a distance needs the tunnel
   to be the reliable door, and right now nothing in it would notice a window like that: no keepalive probe, no
   re-arm, and no field a suite could read to see either the outage or its end. The fix belongs to `lucina-tailnet`
   rather than to a suite step, and that binary is not in this release cycle's reach (gap 4), so it is recorded here
   as a defect with a timestamp rather than as a case that passes.

## 29.6 The tool that segfaults, and the identity check that survived it

Both suites were edited after they ran — header prose only — and the claim "the steps that ran are the steps in the
repo" was proved with `grep -v "^#" <suite> | sha256sum`: `be1fe741…` for timesync and `5966c03f…` for tailnet,
identical on the handset and on the build host. That is the digest that matters, and the reason it is the one to cite
is that the tailnet header *did* change afterwards: the sentence claiming case 5 "spends twelve seconds with `wlan0`
down" was wrong about the file it sits above — six seconds cut, six waiting for the link to come back. Fixing it moved
the full-file digest from `f8b704a8…` to `a3b4681e…`, the file the fourth run started from at 23:51:38Z, and that run
printed the same `3a833ab8…` report the other three had. The paragraph naming the four runs then had to be rewritten,
so the file as published is `944b0726…` — on the handset and on the build host at 23:53Z — while `5966c03f…` did not
move at any point in that sequence. Two digests, two different questions: only one of them is the gate.

It was not proved with `diff`, because this handset's `busybox diff` **segfaults**: measured 23:38Z on two one-line
files, exit **139** — the same rc as its `awk`, which `docs/27` § 27.5 already had to work around by doing the
arithmetic in shell instead. A crashed comparison prints nothing, so a `diff`-based identity check on the phone returns
an empty result that reads exactly like success. That is the shape of defect this series keeps meeting: an instrument
that reports the absence of a difference because it never got as far as making one.

## 29.7 What is still open

`lucina-shell` has no suite, and this release deliberately did not write one: it is another lane's crate, its door to
the glass is `--fb /dev/fb0`, and a case that took the screen would fight the running panel and spend part of the
three supervised starts `/init` allows per boot. `docs/19` § 19.7 now reads one app untested, with that reason. The
status file's stale `control_connected`, the RAM logs, the missing netdev and the unread hosts file are on the open
list above. Nothing was built, installed or flashed in this window; the private worktree waits for the fast check to
run when the queue's quiet window ends.
