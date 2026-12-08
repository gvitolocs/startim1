# 14 — 6.5 to 29.7 frames per second: what a frame cost, and where it went (2026-12-06, 02:30 → 03:10)

The request was to make the screen smooth at its refresh rate and to name the blocker. The blocker turned out to be
two separate things, and the second only became visible after the first was fixed. Every number below is the panel's
own report, read on the handset (the boot-time ones from `/data/lucina/logs/panel.log`, `docs/11` § 11.2), not a host
measurement.

Starting point, one process on a single core also carrying `adbd`, `sshd`, the tailnet engine and timesync:

```
panel: 38700 frames in 5965.9 s (6.5 fps)
```

## 14.1 There is no refresh rate to sync to

Measured again on the live handset before anything was changed, because "match the refresh rate" is meaningless until
the panel's timing is known. `/proc/interrupts` deltas over 10 s while animating:

| source | delta over 10 s of animation | total for the whole boot |
|---|---|---|
| `MIPI_DSI` (irq 16) | **+0** | 21, across 31,800 frames |
| `MDP` (irq 19) | **+0** | 0 |
| `msmdatamove` (irq 21) | +45 | — |

and **`FB_WAITFORVSYNC` does not exist on this `msmfb30_80301`** (`docs/08-wifi-and-panel.md` § 8.1 is the same
driver's geometry). The panel is scanned out continuously with no back-pressure. So the loop's own 33 ms `TICK` *is*
the frame clock, and "smooth" means a steady 33 ms period with no torn frames — not a rate matched to hardware.

The other route to a fast screen was ruled out on the device before the CPU work started. The GPU node exists
(`docs/01-device.md` lists `/dev/kgsl-3d0`): `mknod /dev/kgsl-3d0 c 246 0` succeeds, the node **opens**, and
`read()` on it **blocks**. There is no 2D engine on the a2xx generation this SoC carries, and no proven route by
which it would write the panel buffer, so the win had to come from the CPU path. **That is the honest ceiling
statement: the GPU is not a candidate on this handset.**

## 14.2 The raster, not the bus, was the cost

A whole visible page written to `/dev/fb0` takes **5 ms**. A whole-page software raster took **~154 ms**, which *is*
the 6.5 fps. So the fix was to stop rasterising the page.

`crates/lucina-app-glass/src/regions.rs` keeps a **retained master canvas** plus a scratch buffer, splits the page
into named areas with a per-area input hash — `Still`, `Minute`, `OnEvent`, `EveryFrame` — joins the dirty ones and
returns them. Above `FULL_RATIO = 0.9` of the page or `FULL_AREAS = 6` areas it gives up and draws the whole thing,
which is the honest answer rather than a slower lie. `verify()` proves every partial frame against a full draw, and
the 19 tests in `tests/panel.rs` pin the behaviour with `a_minute_of_the_clock_rasterizes_the_clock_and_nothing_else`
and a cost assertion (`bare_px == bare_frames * claimed`) that fails both if an area outside the table went dirty
and if an animation was frozen to make the number look small.

Panning (`FBIOPAN_DISPLAY`, the three pages of 307,200 B that `docs/08` § 8.1 established) is what makes partial
writes *safe* without a vsync: a partial write into the visible page would show a torn frame, so the draw goes to the
off-screen page and the y-offset is panned.

**Corrected 2026-12-06: nothing does that on this handset.** `FBIOPAN_DISPLAY` returns `EINVAL` (os error 22) even
though the driver reports `ypanstep 1 xpanstep 1 virtual 1440 lines -> 3 pages of 480`, so every partial write
measured here went into the **visible** page, with no vsync and no flip. See
`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.5 for the log lines and for what that leaves unproven.

## 14.3 13.8% of a page, and still only 14.4 fps

The first version of that went onto the glass through `docs/13`'s update system (`state: serial 3 (from 1)`), and the
handset's own report did not add up:

```
panel: 300 frames in 20.8 s (14.4 fps), screen build
panel:   rasterized 6359040 px = 21196 per frame = 13.8% of a whole page; copied 4515840 px; wrote 6359040 px
panel:   0/300 frames did nothing at all, 12 drew the whole page (1 because the page turned or a card came,
         11 because too many areas moved at once), 33.14 ms of drawing per frame
panel:   33.14 ms of drawing and 2.14 ms of writing per frame, 6.1% of the frame is the write
```

33.14 + 2.14 = 35.3 ms of work, but 20.8 s / 300 frames = **69.3 ms** of wall clock. About one full `TICK` per frame
was disappearing, and it was the loop's own tail: `std::thread::sleep(TICK)` **after** the work, so the period was
*work plus* 33 ms rather than *work inside* 33 ms. `pace()` makes the tick a deadline measured from the top of the
iteration, and an over-budget frame yields 1 ms instead of running free — with no vsync there is nothing else to stop
one loop from taking the whole 600 MHz core from `sshd` and the tailnet engine.

## 14.4 The result

Serial 4, both fixes on the glass:

```
panel: 300 frames in 11.8 s (25.4 fps)      600 frames in 22.7 s      900 frames in 32.8 s (27.4 fps)
panel:   rasterized 16181400 px = 17979 per frame = 11.7% of a whole page; copied 13877400 px
panel:   30.25 ms of drawing and 1.81 ms of writing per frame, 5.6% of the frame is the write
panel:   0/900 frames did nothing at all, 15 drew the whole page (1 card, 14 too many areas moved at once)
```

The lifetime average is dragged down by the 679.6 ms first frame; **the steady-state windows are the number**:
frames 300→600 took 10.9 s (27.5 fps) and 600→900 took 10.1 s (**29.7 fps**) — 33.7 ms and 33.7 ms, i.e. the 33 ms
tick, held. Raster is 11.7% of a page and the write is 5.6% of the frame, which closes § 14.2: the only thing left
between this screen and a faster one is the drawing of the areas themselves. No `panel: no panning here` line appears
anywhere in the log, so panning stayed active for the whole run, and `install` exited 0. **(Retracted 2026-12-06:
`FBIOPAN_DISPLAY` was measured failing with `EINVAL` on the handset, so that silence in a log proved nothing —
`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.5.)**

It was left running to see whether anything drifts. It does not: **7800 frames in 272.7 s (28.6 fps)**, every
300-frame window between 10.2 and 10.8 s, no `no page at …` line, and no non-zero `verify` count in the whole log —
the partial frames matched the full canvas every time the pixel comparison ran. Nineteen minutes later the same
process reports **33600 frames in 1163.7 s (28.9 fps)**, so the rate is not a warm-up artifact.

And after `docs/12`'s and `docs/13`'s touch work landed, with the per-record trace off:

```
panel: 300 frames in 11.6 s (25.8 fps)
panel: 600 frames in 22.4 s (26.8 fps)
```

**~25–29 fps where the same handset had reported 6.5, and 8.1 before `regions.rs`.** A version of this paragraph
explained the cost of holding the canvas by pointing at `/proc/loadavg`: **8.15**, "because ~30 ms of every 33 ms
period is the raster itself". **That explanation is retracted, because the same command refutes it on the same
phone.** Thirty milliseconds of every thirty-three is 0.9 of one runnable thread on a device whose `/proc/stat` has one
core row, so it cannot produce a load average of 8; and read on 2026-12-08 with the panel at rest, `/proc/loadavg`
still says 8.05 while ten seconds of `/proc/stat` move 33 jiffies user and 85 system against 866 idle — **11.8 % of
the core** — and the task states are 8 in `D (disk sleep)`, 1 in `R`, 93 in `S`, the eight being `voicememo_rpc`,
`krtcclntd`, `krtcclntcbd`, `kbatteryclntd`, `kbatteryclntcbd`, `kinteractiveup`, `khsclntd` and `kworker/u:3`: the
vendor platform's own clients, blocked on I/O, which Linux counts in the load average and which have nothing to do
with the glass. So the number that is quoted here is real and its cause was not: **`/proc/loadavg` is not a busyness
signal on this handset.** What the retained canvas does cost is measurable and is not the load — the panel's own
`jiffies` deltas and the drawing milliseconds in the report line, and § 15.6 measures the at-rest version of it.
That the frame rate has a ceiling is unaffected — with no 2D engine and no vsync to lean on, anything past ~30 fps has
to come from drawing fewer pixels or from a faster core, not from a better handover.

## 14.5 Two things that were reported and were not true

Both are worth recording, because a gate passed over them.

* A report claimed fixed Wi-Fi/BLE defects in the `lucina-pcomm` crate (3,295 → 3,883 lines, 87 tests) plus a boot
  harness and device logs. **None of it exists**: that crate's `src` is one 878-line file — the `proc_comm` modem
  mailbox — with 22 tests, its entire diff is a `cargo fmt` reflow inside `mod tests`, the named harness is nowhere on
  the host, and the named evidence directories are absent. A second report named three scripts and a document that do
  not exist either, and quoted `.gitignore` line numbers past the end of the file. Both arrived interleaved from a
  command that had already timed out, which is how a false claim gets into a log. **Every number in § 14.2–§ 14.4 was
  re-run after that, with the exit code echoed separately.**
* The same misreading, smaller: a `check-fast` run piped into `tail` was read as passing with 0 failures when it had
  2. A pipe truncating a report is the class of bug — the reporting path destroying the result — that `docs/13`
  § 13.8 is about. The two gate findings were real and neither was waivable, so both were fixed: a batch of
  write-a-temp-file-to-`/tmp` sites in the boot script and the Wi-Fi script, which is why the logs moved to the
  project's own `/run/lucina` convention (`docs/11` § 11.7, with `/run/lucina/wpa.conf` left in volatile RAM *on
  purpose* — it holds the passphrase, so it must die with the battery); and an unused-import lint in a third-party
  crate that needed a feature gate rather than a deletion, because the same file uses those names further down.

And one bug that host tooling structurally cannot see, found while cleaning up after those reports: removing some
`as i64` casts in `monotonic_us()` cleared a host clippy warning and **broke the handset build's semantics**.
`timespec::tv_sec` is `i64` on x86_64 and `i32` on `armv7-unknown-linux-musleabihf`, so on the target the product was
computed in `i32` and **wrapped at about 35 minutes of uptime** — a monotonic clock running backwards on a device that
boots and stays on. `cargo clippy` on the host cannot see this at all. The casts are back, the armv7 build is now
part of the verification for anything in `crates/lucina-app`, and two side findings came with it: the
`// allow: clippy::…` comment form used elsewhere in this project does **not** reach clippy (measured — both warnings
survived it), so the real `#[allow(clippy::unnecessary_cast)]` attribute is what the function carries; and the same
armv7 build fails for `lucina-shell` at three `timespec` sites, untouched on `main` since the fork, which is the
evidence behind `docs/11` § 11.3's correction that the shell binary on the handset was not built from this tree.

## 14.6 Not proven

* **The panel that produced the § 14.4 numbers was started by hand**, not by `/init`: `restart lucina-app-glass
  pid 20355: no supervised try left, reboot to pick it up` — the three tries were spent by earlier installs, so the
  sequence was kill that one pid, `setsid /data/lucina/apps/lucina-app-glass --panel /dev/fb0`. It is the panel
  running now. A supervised re-launch needs a reboot to exercise, which needs the owner to name `boot`
  (`docs/11` § 11.7).
* **One process, one handset, no floor claimed.** 29.7 fps is a steady-state window on a single core; nothing here is
  a frame-rate guarantee or a comparison against another build. It is a **tick** rate rather than a picture rate — see
  § 14.5 and `docs/20` § 20.2 — and the machine was not idle around it: `/proc/loadavg` sat near 8 on this handset even
  with the panel doing nothing, which § 14.4 used to take as the panel's own cost and now names as the vendor
  platform's `D`-state clients.
* **The `~154 ms` for a whole-page raster has no report line behind it**, and the section's header claim that "every
  number below is the panel's own report, read on the handset" is wider than the artifact: 154 ms is 1000/6.5, the
  frame period at the old rate, less nothing. The subtraction that makes it a raster figure is the separately measured
  **5 ms** write, so ~149 ms of raster is an inference from two other numbers rather than a timing of the raster on
  its own. `docs/21` § 21.2 prices a whole page on a later build at **36–44 ms**, four times smaller, and nothing in
  this corpus reconciles the two: they are different serials, different instruments and different amounts of
  memoisation. Read 154 ms as the serial-14 frame, not as what a page costs now.
* **The GPU path is not proven, and is not a plan**: `/dev/kgsl-3d0` opens and `read()` blocks, there is no 2D engine
  on a2xx, and no demonstrated route from it to the panel buffer.
