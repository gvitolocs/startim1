# 31 — The envelope: every number a kernel change or a new app has to fit

`docs/01-device.md` describes the handset as the vendor shipped it. This file is the other half: the envelope it
presents to *our* code, measured on the running device. It exists because the same five limits get rediscovered in
every lane — that the tick is 10 ms, that `load average` here is not a measure of busyness, that opening `/dev/fb0`
to ask a question changes the glass, that `/data` has single-megabyte headroom, and that an update may name at most
23 files with 23-character names.

Every figure is either read off the handset on **2026-12-09** over the cable, or is a constant in a source file, with
the file and line given so it can be re-read rather than believed. `docs/19` §19.8 is the rule this sheet follows:
measure the instrument before the subject. Where a number is only an inference, or is a measurement nobody has
repeated, it is in §31.12 and not in a table.

## 31.1 The silicon, and the kernel that is already on it

| | |
|---|---|
| SoC | Qualcomm MSM7x27A (`Hardware: QCT MSM7x27a FFA`), one core |
| CPU | ARMv7 rev 1 (`v7l`), `CPU part 0xc05` = Cortex-A5 |
| ISAs present | `swp half thumb fastmult vfp edsp thumbee neon vfpv3` — NEON **is** available |
| BogoMIPS | 670.23 |
| Running speed | `scaling_cur_freq` = `scaling_max_freq` = `cpuinfo_max_freq` = **1,008,000 kHz**, governor `performance`, `cpuinfo_min_freq` 122,880 kHz, `scaling_driver` `msm`, one `affected_cpu`. The ladder is not exported — `scaling_available_frequencies` does not exist as a file — but `stats/time_in_state` is, and it settles the question: `122880 0`, `245760 0`, `320000 0`, `480000 0`, `600000 1`, `1008000 29344600`, with `total_trans` = **1**. Those 29,344,601 ms are the whole of that boot (`/proc/uptime` 293,456.12 s), so the core sat at 1,008,000 kHz for 99.997 % of it. Quote this row rather than the ~600 MHz and 116 MHz figures elsewhere in the corpus: 600 MHz is one of the six OPPs, and this handset has occupied it for one millisecond. `cpuinfo_transition_latency` is 50,000 ns |
| Kernel | `2.6.38.6+`, `#1 PREEMPT`, built `Sat Jun 8 14:57:28 CST 2013` by gcc **4.4.3** — you cannot rebuild this kernel with a modern toolchain and expect the same code |
| Machine | ATAG handoff, `CONFIG_OF` unset (`docs/01-device.md`) — there is no device tree to edit; platform devices are C tables inside the kernel |
| L1 cache line | `CONFIG_ARM_L1_CACHE_SHIFT=5` → **32 bytes** |
| Kernel page | 4 KiB |

The four config symbols that change how you write code:

| symbol | value | what it forbids or allows |
|---|---|---|
| `CONFIG_HZ` | **100** | the kernel tick is 10 ms. A 33 ms frame budget is timed on a 10 ms clock, so every `poll`/`nanosleep`/`select` timeout quantises to 10 ms. Pacing finer than that needs `clock_nanosleep` against `CLOCK_MONOTONIC` and the acceptance that the *floor* is still the tick |
| `CONFIG_PREEMPT`, `CONFIG_PREEMPT_RCU` | `y` | a 33 ms loop is preemptible; a long spinlock in a driver is felt by the glass within one frame |
| `CONFIG_VMSPLIT_3G`, `CONFIG_PAGE_OFFSET` | `y`, `0xC0000000` | 3 GiB user / 1 GiB kernel, and `VmallocTotal` is 729,088 kB of that 1 GiB. `CONFIG_HIGHMEM` is unset: 165 MB all maps directly |
| `CONFIG_LOG_BUF_SHIFT` | **18** | 256 KiB of kernel log, starting at boot, wrapping. This is why `dmesg` is blind to late events — see §31.12 |

`CONFIG_TRACING_SUPPORT=y` but there is **no `CONFIG_FTRACE`**: the function tracer, `set_ftrace_filter`, irqsoff
tracing and stack tracing are all absent. `CONFIG_MSM_DEBUG_UART_NONE=y` and `CONFIG_MSM_PM_TIMEOUT_HALT=y`
together are the harshest pair on this sheet: there is no debug UART to print on, and a power-management timeout
**halts** rather than recovers. A kernel change that hangs a resume path on this handset produces a black, silent,
unreachable device with no trace — which is why `docs/10` puts every flash write in the bootloader and why the
`recovery` partition is the only one this project writes.

`CONFIG_KALLSYMS_ALL=y` and `/proc/kallsyms` being world-readable is the one piece of good luck: symbol addresses
are available for the live-analysis method `docs/16` and `docs/27` use (`docs/01` keeps the captured table).

## 31.2 Memory — the binding constraint

Measured 2026-12-09:

| | |
|---|---|
| `MemTotal` | 155,420 kB (`docs/01`'s 165 MB is the boot log's `Memory:` line; the difference is the kernel and its reservations) |
| `MemFree` | **2,752 kB** (4,052 kB earlier the same morning — it lives in the 2–4 MB band) |
| `Cached` / `Shmem` / `Slab` | 126,252 / 13,288 / 14,136 kB |
| swap | **none**: `SwapCached 0`, `pswpin 0`, `pswpout 0` |
| `CommitLimit` | 77,708 kB = half of RAM, because there is no swap |
| `min_free_kbytes` | **1,635** — the free pool sits about 1.1 MB above the low watermark, permanently |
| `overcommit_memory` / `_ratio` | 0 / 50 |
| `threads-max` / `pid_max` | 2,399 / 32,768 |
| stack rlimit | 8,388,608 B soft, unlimited hard |

The two counters that say what this costs:

```
allocstall           884          # times a process was made to reclaim for itself
pgscan_direct_normal 30168        # 118 MB scanned by the allocating process, not kswapd
pgrefill_normal      112424
pgmajfault           1559         # with no swap, every one is a read back off flash
```

and the fragmentation that goes with it:

```
Node 0, zone Normal   400  71  29  6  0  0  0  0  0  0  0
                      ^o0  o1  o2  o3  ^o4 and above: no free block anywhere
```

**There is no contiguous physical block larger than 32 KiB (order 3, six of them) on a phone that has been up 3.4
days.** Consequences that are easy to get wrong:

* a kernel allocation of order 4 or more — a 64 KiB DMA buffer, a coherent region, most `kmalloc`s above 32 KiB —
  will fail at runtime even though 120 MB is "free", and the failure will be silent unless you check the return.
  Allocate order 0–2, or `vmalloc` (729 MB of vmaddr), and never assume a large `kmalloc` succeeded.
* with 1.1 MB of margin over the watermark, an app that allocates in its frame path is *expected* to enter direct
  reclaim some of the time. That is where tail latency on this device lives (§31.4).
* `VmSize`/`VmRSS` of the panel, the reference for "what one app costs": **8,172 kB virtual, 6,672 kB resident, 1
  thread** (pid 2321). An app that doubles that is doubling the pressure on a pool with 2.7 MB in it.
* 1,559 major faults with no swap means text and font pages *are* being evicted and re-read from NAND: keep a
  hot path's code and data small enough to survive, and map a font once rather than per page.

## 31.3 `load average` on this handset is not a measure of busyness

`/proc/loadavg` read `8.06 8.10 8.08 1/109` on a **single-core** machine: 8, with one runnable task out of 102 tasks.
This is not a new finding — it is `docs/26` §26.9, which took a published cause apart, and `docs/14` §14.4 now carries
the retraction. Reading the tasks again on 2026-12-09, with their `wchan` this time:

| pid | comm | wchan |
|---|---|---|
| 26 | `voicememo_rpc` | `__msm_rpc_read` |
| 81 | `krtcclntd` | `__msm_rpc_read` |
| 82 | `krtcclntcbd` | `rpc_clients_cb_thread` |
| 83 | `kbatteryclntd` | `__msm_rpc_read` |
| 84 | `kbatteryclntcbd` | `rpc_clients_cb_thread` |
| 93 | `khsclntd` | `__msm_rpc_read` |
| 89 | `kinteractiveup` | `kthread` |
| 6020 | `kworker/u:3` | `rr_read` |

Seven of the eight are parked in an **uninterruptible** read, and the waiting functions are the
`CONFIG_MSM_ONCRPCROUTER` RPC router's own. So:

* never use load, or "N tasks in D", as a pass/fail signal for anything on this phone (`docs/26` §26.9);
* the same eight names, on the same core, on 2026-12-08 and again on 2026-12-09 says these are permanent residents,
  not a jam;
* **untested inference, recorded here so it gets tested rather than repeated as fact:** the thread names, read against
  `CONFIG_MSM_RPC_VIBRATOR=y` and `CONFIG_MSM_ADSP=y`, suggest the battery gauge, the RTC and the vibrator reach Linux
  through RPC to the AMSS side. If that is right then any of the three can be alive at its sysfs node and stale at the
  source, which is what §31.12's two open battery questions turn on. `CONFIG_MSM_RPCSERVER_WATCHDOG=y` and
  `CONFIG_MSM_RPC_PING=y` mean RPC is a supported thing for a driver to add — with §31.1's halt hazard attached.

## 31.4 The glass: geometry, and the frame budget it has to fit

Framebuffer, read from `/sys/class/graphics/fb0/`:

| attribute | value | meaning |
|---|---|---|
| `bits_per_pixel` | 16 | RGB565; a page is 320 × 480 × 2 = **307,200 B** |
| `stride` | 640 | exactly 320 × 2, no padding — a row is contiguous |
| `virtual` | `320,1440` | three pages: `CONFIG_FB_MSM_TRIPLE_BUFFER=y` |
| `rotate` | 0 | portrait, no rotation cost |
| `msm_fb_type` | `unknown panel` | the driver will not name the panel to us |
| node mode | `/dev/fb0` is `crw-rw-rw-` | any uid can write the glass — see §31.5 |

`CONFIG_FB_MSM_MDP30=y` and `CONFIG_FB_MSM_MDP303=y`: the display engine is compiled in and it can copy, so a blit
path exists in principle. Nothing we ship uses it (`docs/14`). Neither does anything use the GPU, and the reason is
not that it is missing: `CONFIG_MSM_KGSL=y` with `CONFIG_MSM_KGSL_MMU=y`, and **`/dev/kgsl-3d0` is present on our
rootfs at `crw-r--r-- root:root` (246,0)** — `docs/01-device.md` listed it world-writable under Android and recorded
that it was deliberately left alone because of the kgsl LPE family. Anyone taking up GPU work starts from a node that
is there, readable as root, and has no userspace GL stack beside it.

The panel is MIPI-DSI, **video mode**: `CONFIG_FB_MSM_MIPI_DSI_HX8357=y` with
`CONFIG_FB_MSM_MIPI_HX8357_VIDEO_HVGA_PT=y`. In video mode there is no tearing signal back to the host, so *the
refresh rate of this handset is not measurable from Linux at all* — there is no counter to read. Every "fps" number
we publish is frames **achieved** against the app's own timer, never frames delivered to hardware, and `docs/14`'s
and `docs/15`'s figures must be read that way.

The app's own numbers, from `crates/lucina-app-glass/src/panel.rs`:

| constant | value | line |
|---|---|---|
| `TICK` | 33 ms — the deadline a frame is judged against | `panel.rs:73` |
| `DARK_TICK` | 100 ms — the pace while the glass is down, which sets touch-to-light latency | `panel.rs:77` |
| `REPORT_EVERY` | 5 s — block written while lit | `panel.rs:175` |
| `DARK_REPORT_EVERY` | 60 s — block written while dark | `panel.rs:178` |
| `DESIGN_W` | 360.0 dp; the page is 320 px, so `K = 320/360` (`docs/15`) | `panel.rs:66` |
| histogram buckets | 8 / 16 / 25 / 33 / 50 / 100 / over-100 ms, plus `worst` and a miss count | `panel.rs:1507` |

Five runs of one case — `startim1-glass.suite`, under the name it carried until the last row of this table made it a
lie ("a turn's worst frame is no longer a photograph being blurred") — across four releases of the app:

| release | finished | fps | px/frame | draw_ms | write_ms | frames past 33 ms | **worst_ms** | gate |
|---|---|---|---|---|---|---|---|---|
| 34 | 2026-12-08 | 27.2 | 45,080 (29.3%) | 11.32 | 2.01 | 37 of 43 | 116.7 | pass |
| 36 | 2026-12-08 | 26.8 | 44,744 (29.1%) | 11.86 | 1.95 | 39 of 42 | 100.2 | pass |
| 37 | 2026-12-08 | 24.1 | 30,394 (19.8%) | 12.67 | 2.29 | 26 of 26 | 118.2 | pass |
| 42 | 09:04Z | 27.0 | 44,423 (28.9%) | 11.31 | 2.05 | 36 of 42 | **142.7** | **FAIL** |
| 42 | 09:36Z | 27.9 | 49,286 (32.1%) | 11.27 | 1.97 | 42 of 48 | **55.2** | pass |

Read the columns that did *not* move. `draw_ms` is 11.27–12.67 ms across all five runs, so the rasterizing is steady and
well inside the 33 ms; the achieved rate is 24–28 fps; and the miss count is nearly the frame count every time — 36 of
42, 42 of 48, and 26 of 26 in the serial-37 run — i.e. almost every frame that draws misses the deadline, which is
`docs/19` §19.4's published finding and not a new one. The column that moves is the **maximum**: on one release, from
two copies of the suite whose **executed steps are identical** (the digest caveat below), it read 142.7 → 55.2 ms between
runs forty minutes apart. 2.6×.

Both halves of that are evidence, and they cut against the easy reading:

* the 142.7 ms frame **happened**. It is not a stale pin, a parse artifact or another binary: same installed panel,
  same step, same threshold, and the block printed `11.31 ms drawing + 2.05 ms writing` beside it, leaving about
  130 ms in which the app was not drawing and did not count anything.
* the gate **cannot certify it either way**. `worst_ms <= 120` is a threshold on a maximum taken from the 42 or 48
  frames that drew inside one 5 s window, and a maximum of a sample that small has no concentration at all. This is the
  same instrument defect `docs/26`
  recorded when `ticks >= 100` answered 89 / 112 / 97 / 115 on one binary, in a stricter form: a count wanders a little,
  a maximum wanders completely. A red run that goes green when re-run without a change is a question about the gate
  before it is a question about the handset.

So this sheet publishes neither "serial 42 regressed" nor "the panel is fine". What it publishes is that per-frame cost
is stable, that the tail contains an intermittent ~130 ms event, and that §31.2's two candidates — direct reclaim
entering the frame path, and a write blocking on a UBIFS commit — fit an event that appears on some runs and not others
better than a code path does. Neither has been shown to be the frame, and §31.12 keeps the cause unproven; what is now
disproved is that the gate as written measures it.

One instrument caveat attached to these two rows, because the digests differ: the 09:04Z run was executed from a
phone-side copy of the suite whose **executed steps** are identical to the repository file but whose in-case comment
prose was still keyed to serial 40 — steps digest `9f40e8b2e16c34c6…` against the repository's `7311822792b5af67…`. The
two-digest rule strips only column-0 `#` lines, so prose inside a case moves the digest without moving a single step.
The 09:36Z run used the repository file itself.

**The gate that replaced the maximum.** The ruling on the pair above was to gate on the percentile the histogram buckets
already count, and to keep 120 out of it. `crates/lucina-apptest/src/panel.rs` now keeps the block's seven counts as
`buckets: Option<[f64; 7]>` — read by anchor token, with the anchors *counted*, so a reworded line leaves the histogram
absent rather than shifted one place — and answers `p50_ms`, `p90_ms`, `p95_ms`, `p99_ms` by nearest rank over
`BOUNDS = 8/16/25/33/50/100` plus an open bucket that reads as infinity (`panel.rs:91`). The step is
`panel ${log} p90_ms <= 100`, and the case is now `"a tenth of a turn's frames still fit under the 100 ms bucket"`,
because a case named for a worst frame that gates a percentile is exactly the defect this corpus argues about.

| window | finished | buckets 8/16/25/33/50/100/over | drew | worst | p50 | p90 | p99 | `worst<=120` | `p90<=100` |
|---|---|---|---|---|---|---|---|---|---|
| serial 42, red | 09:04Z | 0/0/2/4/27/8/1 | 42 | 142.7 | 50 | 100 | >100 | **FAIL** | pass |
| serial 42, green | 09:36Z | 0/0/2/4/37/5/0 | 48 | 55.2 | 50 | 100 | 100 | pass | pass |
| serial 42, new gate | 10:02Z | 0/0/2/5/35/7/0 | 49 | 54.9 | 50 | 100 | 100 | pass | **pass** |

Read the third row's arithmetic, because `p90_ms = 100` is easy to over-read: 49 frames drew, 42 of them cost ≤ 50 ms and
seven sat in the 50–100 ms band, **none went past 100 ms**, and the 45th of 49 in rank order lands in the bucket whose
upper bound is 100. The answer's resolution is the bucket width, so a threshold belongs on a bound and nowhere else —
which is why 120 cannot survive the change: 120 was a midpoint between serial 23's 125–162 ms windows and serial 24's
54.5 and 59.4 ms, and a percentile can only ever answer 8/16/25/33/50/100/∞.

`p90` rather than `p99` for one reason: **at n ≤ 100 the nearest rank of 99 % is n itself**, so p99 *is* the maximum and
would reimport the fragility — rows one and two above read p99 as >100 and 100, which is 142.7 and 55.2 wearing a
statistic's name. The 411-frame block of `docs/18` shows the other half: 1 % of 411 is 4.1 frames, only one went over
100 ms, so there p99 is a real percentile (100) rather than the outlier (400.9 ms).

What it costs, stated rather than glossed: a tenth of a window is not where a single frame lives. The block that
motivated the case in the first place — `docs/18`'s 411 frames, one of them 400.9 ms — reads **p90 = 50**, so this case
can no longer fail the build it was written for. The worst frame is still printed in every step line, for a human.

And over the whole log, the two gates are not the same question. `grep "frames that drew" /data/lucina/logs/panel.log`
gives **5,662 blocks**; the reader parsed every one, and in every one the four buckets under 33 ms sum exactly to the
block's own `drew − miss` — two independent counts of the same frames agreeing 5,662 times. **588** of them hold 20–100
drawing frames, which is the size of the window a turn case reads (42, 48 and 49 in the three rows above). The other
5,074 are not windows this gate could be handed: **4,553 counted no drawing frame at all** because the glass was dark,
399 held between 1 and 19, and 122 were larger — a heavy animation window reaches 112, and blocks written before the
panel reported on a wall clock span minutes. The comparison below is therefore restricted to the 588 this gate can
actually be given, and the direction of it does not depend on that cut: across all 5,662 blocks, 248 had a frame past
120 ms and 39 had a p90 past 100:

| | count | of 588 |
|---|---|---|
| at least one frame over 100 ms | 242 | 41 % |
| `worst_ms > 120` — the old gate would fail | 185 | 31 % |
| …and the whole >120 ms tail is **one single frame** | 107 | 18 % |
| old gate fails, new gate passes | 174 | 30 % |
| `p90 > 100` — the new gate fails | 18 | 3.1 % |
| …of which the old maximum passed | 7 | 1.2 % |

So a frame over 100 ms is ordinary on this handset (41 % of windows), which is what `worst_ms <= 120` was silently
gating on and why 142.7 arrived forty minutes after 55.2 with nothing changed. But the new gate is not merely the softer
one: it fails 18 of these windows and **7 of them the maximum passed** — windows where a tenth of the frames went past
100 ms without any one frame being the story. Those are the regressions worth catching, because they say the draw path
got slower for a class of frames rather than once.

The citable run of the new gate, off the handset at 10:02Z against the same installed 3,410,660 B `lucina-app-glass`
(`0ffa6882…`, named by `staged/42/update-record` — the case that pins it is the run's first two steps): **23 cases, 232
steps in 378 s — 23 pass**, `rc` = `0`, report 28,725 B
`1277c11e9972a0cc98c35b867192485fec8dfdff60a3ed8ac12f3d72aa90a8ec`, pushed runner
`7a0daa164a5c441b937c1df285bca60fea498c0abb7aec9da09b54ffd1de47ee` (964,944 B) and suite 40,051 B
`4bd69b0f525465741fb04bb62d8cc006194c3f09ba7fe3fb0e5749eae26b51e2`, steps digest `224add7975578003` identical at both
ends. Nothing in the installed app changed between the red run and this one: the instrument moved.

The instrument moved again at 16:18Z, and the runs are kept apart on purpose: runner
`26f7ff1c879247bbf1422efa0ada087ecccb2881939e2d5abafc9fdb81e29891` (966,176 B — `push` learned to quote a case filter,
`docs/19` § 19.8) against the same suite `4bd69b0f…`, **23 cases, 232 steps in 378 s — 23 pass**, `rc` = `0`, report
28,718 B `5573efad14f83b81bd3a9f68e8b7bf86e953558ea8f98eff180bdaa5643f06dd`. Its percentile case closed at
`worst 59.6 ms`, buckets `0/0/2/5/31/7/0` — 45 frames that drew, **none of them past 100** — and the gate line reads
`p90_ms 100 <= 100` all the same, because a bucket is reported by its bound. The same case run alone, at 16:19:00Z (the
`push --case` run that proved the filter, same runner and suite digests), answered `worst 112.2 ms` with buckets
`0/0/1/2/31/10/2`: two frames past 100 ms. The rank still lands inside the bucket — with 46 frames that drew the 90th
rank is the 42nd, and 46 − 2 = 44 frames sit at or below 100 — so that gate tolerates a fourth slow frame and fails on
the fifth. The retired `worst_ms <= 120` would have passed both windows, and this pair is why it is retired: a maximum
that goes 59.6 → 112.2 between two runs of unchanged bytes is not a threshold, while the percentile said 100 both times.
The seven windows in the tally above are where the two gates genuinely disagree. What keeps the runs distinguishable is
the report digest, not the runner: `1277c11e…` is the 10:02Z transcript (still on the phone as
`startim1-glass42b.report`, 28,725 B, where `space` reads 38,012 KiB), and `5573efad…` was this run's own file until the
16:19:00Z one-case run overwrote it — so of the two, only the first is something the handset can still answer for.

The reusable lesson for any app on this glass: **report a window, not a lifetime total, expect the average to hide the
defect, never gate on a maximum without re-running it, and gate on the bucket the instrument already counts** — a
threshold has to be coarse enough to be the thing the code can actually resolve. `docs/18` and `docs/30` §30.4 are the
first two halves of that sentence arriving twice; §31.4 is the last two arriving in one release.

## 31.5 The two knobs, and one thing never to touch

The panel and the lamp are **separate** controls, and this has cost two fixes (`docs/16`, `docs/27`):

| knob | effect | measured cost |
|---|---|---|
| `/sys/class/graphics/fb0/blank` = `4` | `mipi_hx8357_lcd_off`: the controller powers down | 0.169 s (start→end, `screen.rs:6-8`) |
| `/sys/class/graphics/fb0/blank` = `0` | an **`ili9487` reset** and `mipi_hx8357_lcd_on` | 0.280 s to the reset, then 0.170 s |
| `/sys/class/leds/lcd-backlight/brightness` | the actual light, `0..255` | the pin follows within ~0.1 s |

Two surprises in there, both measured and both in `crates/lucina-app-glass/src/screen.rs:1-60`: blanking the panel
does **not** turn the lamp off (`lcd_off` never calls `mipi_hx8357_set_backlight`), and the unblank path resets a
controller named `ili9487` on a kernel built for `HX8357` — the vendor driver carries both. The pixels survive both
edges, which is why the panel keeps its pages across a dark spell.

**The lamps are six nodes, and five of them are not what the led class pretends.** `/sys/class/backlight` exists as an
*empty class* on this handset — `docs/16` §16.4 established that, and it is why brightness is an leds device and never
a backlight device. Read on 2026-12-09:

| node | `readlink -f …/device` | `max_brightness` | now |
|---|---|---|---|
| `lcd-backlight` | `platform/msm_fb.525057` | 255 | 0 (glass dark) |
| `keyboard-backlight` | `platform/pmic-leds` | 255 | 0 |
| `amber`, `blue`, `green`, `red` | `platform/pmic-leds` | 255 | 0 |

Only `lcd-backlight` hangs off the display driver, which is why `docs/16` §16.3 found it moving **gpio-96**: it is a
GPIO lamp. The other five hang off `pmic-leds`, so they are PMIC current sinks, and measured on 2026-12-09 they move
**no GPIO at all** — `/sys/kernel/debug/gpio` was byte-identical (`8f42b5f8…`) before and after all four colour nodes
were taken to 255 and back. Two consequences an app author has to know:

* these nodes have **`blink`, and no `trigger` file**. This is the vendor's PMIC interface wearing the leds class
  directory, not `led_classdev`; any code written against `/sys/class/leds/*/trigger` — the standard way to make an
  indicator follow an event — fails here, and the way to blink one is `blink` or a daemon.
* `docs/27` §27.1 says `/sys/class/leds/` "holds `lcd-backlight` and `keyboard-backlight` and nothing else", and it
  was on that reading that the torch tile was declared a control with no lamp. That sentence is **wrong as published**:
  six nodes were present on 2026-12-09, four of them colour, all accepting and returning 255. What is still unmeasured
  is whether any of them emits light — see §31.12 — so this sheet does not claim a torch exists either. It does mean
  a notification indicator is a hardware question, not a software one.

The four colour nodes each sit at 0 and the keyboard lamp at 0 because the glass was dark, which is `docs/20`'s fix
still holding: it was that release which established `keyboard-backlight` is a real lamp (255 awake, 0 ninety seconds
into standby) and not a second name for the display.

**Never open `/dev/fb0` to ask a question.** On this `msm_fb`, an open — or the last close — is itself an
`lcd_on`/`lcd_off` event (`screen.rs:50`), so the `FBIOBLANK`/`FBIOGET_VSCREENINFO` route churns the
glass. Read the sysfs attributes instead; they touch no descriptor. And because `/dev/fb0` is mode `0666`, *any* app
can write the glass at any time: two writers is a flicker, not a foreground, which is why the panel stops composing
while an app holds it (`panel.rs:951`) rather than contending.

## 31.6 Input: seven nodes, identified by capability rather than number

The panel opens `/dev/input/event1` through `event6` (fds 4–9 of pid 2321), so an injected event on any of them
reaches the UI. That is convenient for tests and dangerous for documentation, because it means "which node is the
touchscreen" cannot be learned from which node a test uses. It was read from the drivers instead, on 2026-12-09,
from `/sys/class/input/inputN/capabilities/*` decoded against `input-event-codes.h`:

| node | `NAME=` | bus in sysfs | capabilities | role |
|---|---|---|---|---|
| `event0` | `bma2x2` | virtual | EV SYN/REL/ABS; ABS_X, ABS_Y, ABS_Z | accelerometer |
| **`event1`** | `ms-msg20xx` | **`i2c-1/1-0026`** | EV SYN/ABS; ABS_MT_POSITION_X(0x35), ABS_MT_POSITION_Y(0x36), ABS_MT_TOUCH_MAJOR(0x30), ABS_MT_TRACKING_ID(0x39) | **the touchscreen** |
| `event2` | `7x27a_kp` | virtual | EV SYN/KEY; KEY_HOME(102), KEY_MENU(139), KEY_BACK(158), 217 | the three front keys |
| `event3` | `7x27a_kp` | virtual | EV SYN/KEY; KEY_VOLUMEDOWN(114), KEY_VOLUMEUP(115) | volume, keypad instance 2 |
| `event4` | `lightsensor-level` | virtual | EV SYN/ABS; 0x28 | light (`stk-oss`) |
| `event5` | `proximity` | virtual | EV SYN/ABS; 0x19 | proximity (`stk-oss`) |
| `event6` | `7k_handset` | virtual | EV SYN/KEY/SW; KEY_POWER(116), 114, 115, 107, 226; SW_HEADPHONE_INSERT, SW_MICROPHONE_INSERT | the side key, and the headset |

Three things to remember:

* **`event1` is the only input device on a real bus.** Every other node lives under `devices/virtual/input/`, so the
  touchscreen is the one node whose existence proves the I2C touch driver bound. Identify nodes by `NAME` plus
  capability mask, never by number: two nodes legitimately share the name `7x27a_kp`, and volume keys arrive on
  *both* `event3` and `event6` — `docs/26` §26.2 is what that costs, and why a mask that drops a code fails in silence.
* A long-press of `KEY_POWER` on `event6` is the only proven hardware gesture for the power menu: `startim1-glass.suite`
  and `startim1-radio.suite` hold `key:116` for 0.9 s and read `power held 0.6 s` back out of `panel.log`, which is the
  pair of numbers the case is built on (`hold:key:116,900`).
* 2.6.38 exports **no** `abs/` sysfs directory and no axis ranges, so the touch coordinate space cannot be read from
  the kernel. The suites inject in the framebuffer's own 0..319 × 0..479 space and it lands correctly, but that is
  evidence, not the driver's declared range — §31.12.

`/dev/uinput` is present, mode `crw-rw----  root:root` (10,223), so a root daemon can create a device rather than
only read one — the userspace half of the button-integration work needs no kernel write.

## 31.7 Storage: 1,400 erase blocks, and where the last megabyte goes

Only these partitions matter day to day; `docs/01-device.md` has all 18. Every one is erasesize `0x20000` (128 KiB),
and `/dev/mtd0..17` plus `/dev/mtdblock0..17` all exist — partitions 0–7 read as zero bytes or `I/O error`, and
**nothing in this project writes any of them from Linux** (`docs/10`).

| | |
|---|---|
| `mtd12 userdata` | `0x0af00000` = 183,500,800 B ÷ 131,072 = **1,400 PEB** |
| UBI | `usable_eb_size` = **126,976 B** (PEB − 4 KiB of headers), volume `ubi0_0` holds `reserved_ebs` = **1,381** LEBs, `data_bytes` = 175,353,856, `alignment` 1, `type` dynamic, `corrupted` 0 |
| what `df` reports | `ubi0_0 156432 113272 38324 75% /data` — **19 PEB sit outside the volume, and the 175,353,856 B the volume holds is reported as 160,186,368 B usable, a 15,167,488 B gap.** The gap is measured; that it is journal and commit space is an inference, and `docs/11` §11.2 already declines to prove UBIFS free-space accounting (it records a 960 KiB delta it could not explain either). Design against the number `df` prints, not the one `data_bytes` does, and write the time beside it: three `space`-step readings taken off this handset inside one boot — **38,276 KiB at 09:36Z (`startim1-glass42.report`), 38,012 KiB at 10:02Z (`startim1-glass42b.report`), 37,284 KiB at 16:18Z (a file since overwritten by a later run)** — the first two still on the phone, 992 KiB apart from the last. No attribution is offered for that 992 KiB: a re-pushed runner, several transcripts and hours of `panel.log` all move in the same direction here and none of them was measured against the delta |
| `CONFIG_MTD_UBI_BEB_RESERVE` | **1** — one bad-block PEB reserved out of 1,400. A PEB that goes bad late has nowhere to go |
| `/system` | `mtdblock11`, yaffs2, mounted **read-only** |
| microSD | `mmcblk0p1`, vfat, 61,777,920 kB, mounted `noexec` (`docs/01-device.md`); what the reading library puts on it is `docs/24` |
| `/tmp`, `/run` | tmpfs, 77,708 kB each — **anything written here is gone at the next reboot** |

`/data`'s 113 MB are distributed (measured, `du -s`, kB):

| path | kB |
|---|---|
| `/data/lucina/update` | **110,620** — of which `staged/` 58,472 and `incoming/` **52,144** |
| `/data/lucina/apps` | 56,068 |
| `/data/lucina/logs` | 5,868 (and `panel.log` alone is 3,897,518 B) |
| `/data/lucina/fonts` | 2,020 |
| `/data/lucina/apptest` | 1,976 |

Two space hazards, both current:

* `update/incoming` holds 51 MB of received bundles that no longer need to be there. Against 38 MB of free space,
  that is a third of the volume parked on a name nobody reads.
* **`panel.log` has no rotation, and it is the clock on `/data`.** Nothing in `crates/lucina-app-glass` renames or
  truncates it. Measured over one window on 2026-12-09 with the glass dark: **645 B in 75 s** — one block, exactly the
  60 s `DARK_REPORT_EVERY`. At the lit cadence of 5 s that same block size is **12 blocks a minute, about 11 MB a
  day** — arithmetic on the two published constants, not a sustained measurement: no handset has been kept lit for a
  day to check it. The measured bracket is narrower and no better for `/data`: read again 41 minutes later, after two
  suite runs, the file stood at **3,969,871 B — up 72,353 B**, about 1.9 % of itself and roughly 2.5 MB/day at that
  partly-dark mix, against 38 MB free. A phone left awake burns its own log space in days either way. The file stands at
  3,897,518 B and has been appended to across boots, so no single uptime produced that figure and this sheet does not
  divide one by the other. `docs/26` §26.4 is why the log lives on `/data` at all (`/init` redirects the panel there,
  so a release that restarts the screen onto `/dev/null` blinds every `log` step) and `docs/11` is why that is the
  right place — it is the only thing that survives. The flip side is that an unbounded file on a 38 MB volume is a
  scheduled failure. Anything that adds a log to `/data` owes it a size or age bound, and the
  `space /data free >= 1024` step in the suites is the alarm.

## 31.8 The release format's hard numbers

From `crates/lucina-bundle/src/lib.rs` and `crates/lucina-appupdate/src/record.rs`:

| limit | value | line |
|---|---|---|
| magic | `LUCINAB1`, `VERSION` = 1 | `lib.rs:40-41` |
| member name length | `NAME_LEN` 24 → a name is at most **23 characters** | `lib.rs:46`, `record.rs:38` |
| members per bundle | `MAX_MEMBERS` 24 → a record may name at most **23 files** | `lib.rs:50`, `record.rs:40` |
| bytes per file | `MAX_FILE_BYTES` = **6 MiB** | `record.rs:44` |
| bytes per release | `MAX_TOTAL_BYTES` = **24 MiB** | `record.rs:47` |
| record text | `MAX_LEN` = 16 KiB | `record.rs:36` |

A one-member `update-record` is 316 B on the wire. `state` names the installed serial, `apps/previous/` is the
rollback slot, and the release key id is `1917f5ee6197c1fd` (`docs/13`). The arithmetic that matters when a release is
assembled: **24 MiB of total against 38 MiB of free `/data`**, so a release of the maximum size can only be staged if
`incoming/` has been cleared — a build that ships 23 files at 1 MiB each is fine, and a build that ships 23 files at
6 MiB each is rejected by `MAX_TOTAL_BYTES` long before the phone runs out of room. The name limit is the subtler
wall, and it does not truncate: a member name of 24 or more bytes is **refused** (`lib.rs:402`), for the reason the
comment gives — `lib.rs:101`, "a name that does not fit `NAME_LEN` with a NUL … would make two members look like one
target". So the wall is a refusal at the format layer both ends share, rather than a silent shortening, which is
precisely the failure the comment names: a truncated name would let two members resolve to one target.

## 31.9 What the release system actually covers on this handset

The format's limits are one thing; coverage is another, and it was measured file by file. For each installed file,
how many of the 17 records in `/data/lucina/update/staged` name it (`grep -l "^file <name> "`, 2026-12-09):

| file | bytes | records naming it |
|---|---|---|
| `lucina-app-glass` | 3,410,660 | **16** |
| `lucina-appupdate` | 635,388 | 5 |
| `lucina-notify` | 398,324 | 2 |
| `net.bin` | 4,676,704 | 1 |
| `chat.bin` | **7,771,880** | **0** |
| `lucina-shell` | 3,856,732 | 0 |
| `lucina-tailnet` | 4,126,732 | 0 |
| `lucina-account` | 3,196,348 | 0 |
| `lucina-accountd` | 3,150,480 | 0 |
| `startim1-input` | 371,548 | 0 |
| `lucina-timesync` | 353,028 | 0 |
| `lucina-sendkeys` | 334,956 | 0 |
| `chat.app`, `net.app` | 90, 53 | 0 |

Three things fall out of that table, and none of them is a claim about history:

* **23,161,847 of the 32,282,923 installed bytes (71.7 %) are named by no retained record.** The sum is a loop over
  `/data/lucina/apps` — `wc -c` per file, `grep -l "^file <name> " staged/*/update-record | wc -l` per file, added on
  the handset — so the table above and this number are the same read; `previous/` is the rollback slot directory and is
  not a file. What a record *not*
  retained means: `staged` holds serials 19, 23–30 and 35–42, so serials 20–22 and 31–34 are gone, and a file shipped
  by one of those would read `0` here exactly as a never-shipped one does. So the honest statement is **"not covered
  by any record the phone still has"**, which is also the honest statement about rollback: those files cannot be
  restored by `apps/previous`, because that slot only ever held what records named.
* **`chat.bin` is 7,771,880 B and the format refuses any file over 6 MiB** (`record.rs:44`). It is not a borderline
  case that slipped through: it is a payload the update system *cannot* carry, installed by hand, owned `1000:1000`
  where every managed binary is `root:root`. Either the cap rises or that file stays outside the release system.
* `incoming/` is 52,144 kB of `.star1` bundles, oldest dated 2026-12-08 09:11, that are the same payloads `staged/`
  already holds unpacked.

## 31.10 Radio, network, USB, clock

| | |
|---|---|
| interfaces | `lo usb0 wlan0 rmnet0…rmnet7 sit0 ip6tnl0` (`CONFIG_MSM_RMNET=y` gives the rmnet pair with the modem; nothing we ship carries IP on them) |
| the state an app may trust | `/sys/class/net/wlan0/operstate`, read as a file. `docs/30` §30.4 is about why one read of it is the whole truth for a transition, and §30.7 about where that single read landed early |
| **there is no DHCP client** | the default route is added by `scripts/startim1-wifi.sh:74`, statically. A new app must never assume an address appeared by itself, and a suite must not test the air while its own case can take `wlan0` down (`docs/29`'s header says why it is pushed over the cable) |
| stack | `CONFIG_INET_TUNNEL`, `IPV6_SIT`, `IPV6_TUNNEL`, `INET6_XFRM_*`, `NF_CONNTRACK`, `NF_NAT` all `=y` — the handset can *be* a tunnel endpoint and a NAT gateway; that is what makes `lucina-tailnet` and `docs/28`'s reachable-after-airplane claim possible at all |
| wireless APIs | `CONFIG_CFG80211=y`, `CFG80211_WEXT=y`, `WEXT_PRIV=y` |
| the vendor `wpa_supplicant` | kills itself on a config file's **ownership**, not only its contents: `0600` root:root → **rc 139 (SIGSEGV)**, `0644` root:root → runs, `0600` owned by uid **1010** (`wifi`) → runs and associates within 20 s (`docs/09` §9.4, isolated by mode on the handset). The binary sets its uid down to 1010 after start, so a root-only-readable config is a segfault rather than an error message. Anything in our code that writes a supplicant config either chowns it to 1010 or makes it group/other-readable, and a supplicant that returns **139** and prints nothing should be checked for this before it is checked for a wrong passphrase |
| Bluetooth | only `CONFIG_MSM_BT_POWER=y` — the power rail, not a stack |
| USB | `CONFIG_USB_GADGET_MSM_72K`, dual-speed (High, not HS+), `VBUS_DRAW=2` mA. `docs/01` keeps the vendor PID table; `/dev/android_adb` is `crw-rw---- root:2000` |
| clocksource | `dg_timer` |
| time | **no RTC driver**, so the clock starts in the past: `/dev` nodes carry `Jan 2 2012` and `/bin/busybox` carries `Jan 1 1970`, both visible in any `ls -l`, and `docs/29` exists because of it. `lucina-timesync` accepts an answer only inside 2026-01-01..2100-01-01, asks the default gateway first, and its boot round writes to `/tmp/timesync.out` — a tmpfs file, so the record of whether boot-sync worked dies at the next reboot (one of the gaps in `docs/29` §29.5) |
| battery | `/sys/class/power_supply/{ac,battery,usb}`; `capacity=100`, `status=Charging`, `temp=34`, `technology=Li-ion`, `health=Good`, `manufacturer=cellon`, `voltage_now=4157`, `current_now=200`, `power_now=5014`, `voltage_max_design=4200`, `voltage_min_design=2800`. **Units are not the documented ones**: 4157 is mV not µV (it matches the 4200 mV design ceiling), and 4157 mV × 200 mA = 831 mW, not 5014 — so `capacity` and `voltage_now` are usable and `power_now` is not. There is no `charge_full` and no `cycle_count`, and `docs/16` §16.4 already recorded that `current_now` sits at ~215 whether the glass is lit or dark, which is why it is a poor witness for anything |
| audio / vibrate | no `/dev/dsp`, no ALSA card nodes in `/dev`. Vibration is `/sys/devices/virtual/timed_output/vibrator/enable` — see §31.12 before relying on it |

## 31.11 The shell on the phone is not a shell, and neither is the runner

The instrument lies more often than the handset does on this device. Measured, with the failure mode:

| thing | behaviour | what to do |
|---|---|---|
| busybox `awk` | **segfaults, rc 139** | `sed`/`grep`, or compute in the app |
| busybox `diff` | **segfaults, rc 139** on two one-line files | compare sha256 instead |
| busybox `ls`, `cat` | **exit 0 on a missing file** | never test existence with them: `[ -f ]`, `[ -d /proc/PID ]`, or the suite's `file … absent` |
| `/bin/tee` | absent | two commands, or a shell redirect outside the runner |
| `/bin/zcat` | **does not exist** (`ls: /bin/zcat: No such file or directory`) | `/bin/busybox zcat /proc/config.gz` |
| `/proc/config.gz` | present, 16,800 B compressed | this is how §31.1's symbols were read; it survives on our rootfs |
| `grep -c` with no match | prints `0`, exits **1** | assert both: `exit 1` and `out 0` |

And the test runner's own limits (`crates/lucina-apptest/src/exec.rs`), which are the difference between a green run
and a real one:

* **the first 2,000 characters** of a command's stdout are kept (`exec.rs:288`), and a step prints at most a
  **160-character** one-line summary (`exec.rs:589`). A `dmesg` step cannot see the end of a 256 KiB ring buffer that
  starts at boot — that is the instrument failing, and `docs/19` §19.8 keeps the rule and the numbers.
* `run` is `execve`, not a shell: no pipes, no redirects, no globs, no `$HOME`. A suite stays readable as a review.
* `log` scans from **the byte the case started at** (`exec.rs:66-69`), and a `panel` step waits up to **60 s** for the
  newest block (`exec.rs:436`) — so size a case's `timeout` to the app's slowest honest block interval (5 s lit, 60 s
  dark, §31.4) and let the step do the waiting.
* a case that times out reports the steps it never ran, and a failing step does not end the case.
* the `p50_ms` / `p90_ms` / `p95_ms` / `p99_ms` metrics are the only ones a suite **computes** rather than reads: they are
  the nearest rank over the seven counts `panel.rs` prints (`panel.rs:91`), so the samples stay the app's and the rank is
  the suite's. Resolution is a bucket width, and a block whose histogram cannot be parsed has no percentile at all — the
  step fails with `; histogram unread` in the line rather than falling back to a number that happens to be readable.
* nothing is written to flash by a suite, by construction: any step naming an MTD device, `/dev/block`, `/dev/diag`
  or a flashing program is refused when the file is parsed.
* that refusal list is **a wall, not a sandbox** — `docs/19` §19.7 states it plainly: it stops a typo in a text file
  from becoming a flash write, and it does not stop a determined `run /bin/dd`, because the tool runs as root on a
  rooted handset. Write a suite as if nothing in it were forbidden; the refusals are there so that the *accident* is
  impossible, not so that the *possibility* is absent.

## 31.12 Impossible, and merely unproved

**Impossible, or forbidden by the project's own rules:**

* writing any NAND partition from Linux. `boot`, `system`, `EFS2`, `MIBIB`, `APPSBL`, `OEMSBL*`, `QCSBL`,
  `SIM_SECURE` are never touched; the only partition this project writes is `recovery`, through LK fastboot, with
  explicit permission each time (`docs/10`).
* reading the modem-side partitions: 0–7 return zero bytes or `I/O error` from Android/Linux, ever.
* a hardware refresh-rate measurement, a vsync callback, or a frame delivered "on time" in the display's own clock —
  video-mode DSI gives the host no signal (§31.4).
* suspend and standby as proven states. `crates/lucina-app-glass/src/screen.rs:59-60` says it in the code: "This
  handset has no proven suspend, so `sleep` and `standby` stay Never." Nothing should sleep until that is measured,
  and §31.1 explains why a failed guess is unrecoverable. `/sys/kernel/debug/wakeup_sources` exists and is the way to
  start.
* ftrace, kprobes-based tracing, a debug UART, `/proc/kcore`.
* a contiguous DMA buffer above 32 KiB after days of uptime (§31.2).
* swap, and therefore an overcommit beyond `CommitLimit` = 77,708 kB.
* a real ambient-light reading from this handset's sensor: it faces outward, and `docs/16` §16.4 measured 159–160 lux
  for a glass painted white with `brightness=0` exactly as for a lit one.
* a shell pipeline inside a suite.

**Unproved — true on this unit on 2026-12-09, claimed nowhere else:**

1. **the ~130 ms of uncounted time behind the worst frame.** §31.2's reclaim numbers and the UBIFS commit are the
   candidates; neither has been shown to be the frame. What the two serial-42 runs settled is that it is
   **intermittent** — 142.7 ms and 55.2 ms from one release and one file (§31.4) — so the open question is what event
   occupies some windows and not others, not why a code path got slower. The gate moved off the maximum for that reason
   (§31.4), and moving it resolved nothing about the cause: a `p90` deliberately does not look at a lone frame, so this
   event is now *outside what the suite measures* rather than explained by it.
2. **that the vibration motor moves.** `echo 60 > …/vibrator/enable` returns 0 and the attribute reads back 0, which
   is the `timed_output` contract; nobody has felt this handset buzz. One hand on the phone settles it.
3. **whether the four colour LEDs emit light.** They are real nodes on `platform/pmic-leds`, they accept and return
   255, and they move no GPIO — but a PMIC current sink has no sysfs witness, so only eyes settle it. `docs/27` §27.1
   carries the erratum now (six nodes, five of them on `platform/pmic-leds`, each with `blink` and **no `trigger`
   file**), and it neither promises a flashlight nor rules one out.
4. **the touchscreen's declared axis range** — not exported by 2.6.38 (§31.6).
5. **whether `capacity=100` is the gauge or a frozen RPC answer** — §31.3's `kbatteryclntd` makes a stale 100
   entirely possible, and `power_now` already fails arithmetic (§31.10).
6. **`lucina-timesync`'s bytes belong to no release.** No staged record names it; it is hand-installed, and
   `startim1-timesync.suite` case 3 asserts the absence so the day it changes is visible.
7. that the release sizes pinned in `TEMPLATE.suite` still describe the installed build — that case is *meant* to
   fail, and `docs/19` §19.5 keeps it as the demonstration that a pin moves when the build does.

## 31.13 If you are writing a new app

In the order the constraints bite:

1. **`armv7-unknown-linux-musleabihf`**, statically linked — the target every release in `docs/10` and `docs/19` builds
   for, hard-float because `Features:` carries `vfpv3`. Two gotchas that have already cost bugs here: `timespec`
   `tv_sec` is **`i32`** on this target and `i64` on the build host, which is how `docs/14`'s product went wrong, and
   the kernel headers are 2.6.38-era, so anything assuming a 3.x `poll`/`epoll`/`eventfd` behaviour needs checking.
   Keep the binary small: a release may hold no file above 6 MiB, and `chat.bin` at 7,771,880 B is already outside the
   format (§31.9).
2. it runs as **root**, and `/data/lucina/**` is its only writable territory that survives a reboot; `/tmp` and
   `/run` are 77,708 kB of tmpfs and are for scratch only.
3. it may read `/proc`, `/sys/class/graphics/fb0/*`, `/sys/class/leds/*`, `/sys/class/net/*/operstate`,
   `/sys/class/power_supply/*`, `/dev/input/event*`, `/dev/fb0`, and anything under `/data` — which is a UBIFS mount on
   `ubi0_0`, so writing `/data` is the only way an app persists anything. It may create
   `/run/lucina/` files and `/data/lucina/settings/*`.
4. it must not open `/dev/fb0` merely to query it (§31.5), must not hold it while the panel is expected to draw, and
   must not write flash, `/dev/diag` or `/dev/rcdiag` at all — `docs/19`'s rule 1.
5. budget: 10 ms clock granularity (§31.1), 307,200 B per page, one core that is also running 102 tasks, 2.7 MB of
   free RAM, and no allocation above 32 KiB that can be assumed to succeed.
6. it gets **one suite case minimum**, and a `panel` or `log` step that measures a window rather than a total;
   `TEMPLATE.suite` is the language, `docs/19` is why the language is shaped that way. A new app with no case is a
   new app nobody tests — that is the whole of `docs/29`.
7. it ships inside 23 files with 23-character names, ≤ 6 MiB each, ≤ 24 MiB total (§31.8), and the release must be
   installable with 38 MB free minus whatever `incoming/` is holding.

## 31.14 Re-measuring this sheet

The commands that produced it, so it can be refreshed rather than trusted:

```sh
S=<the handset over the cable>
ssh root@$S '/bin/cat /proc/version; /bin/grep -E "Processor|CPU part|Features|Hardware" /proc/cpuinfo'
ssh root@$S '/bin/grep -E "MemTotal|MemFree|Cached|Slab|CommitLimit|VmallocTotal" /proc/meminfo'
ssh root@$S '/bin/cat /proc/uptime /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq \
   /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor /sys/devices/system/cpu/cpu0/cpufreq/stats/time_in_state \
   /sys/devices/system/cpu/cpu0/cpufreq/stats/total_trans'
ssh root@$S '/bin/cat /proc/buddyinfo; /bin/grep -E "allocstall|pgscan_direct|pgmajfault" /proc/vmstat'
ssh root@$S '/bin/cat /proc/loadavg; for d in /proc/[0-9]*; do /bin/sed -n "s/^State:\s*\(.\).*/\1/p" $d/status \
   | /bin/grep -q ^D && echo "D $(/bin/cat $d/comm) $(/bin/cat $d/wchan)"; done'
ssh root@$S '/bin/busybox zcat /proc/config.gz | /bin/grep -E "^CONFIG_(HZ|PREEMPT|LOG_BUF|VMSPLIT|PAGE_OFFSET|ARM_L1|FB_MSM|MSM_KGSL|MTD_UBI|MSM_ONCRPC|YAFFS)"'
ssh root@$S 'for n in 0 1 2 3 4 5 6; do echo "event$n $(/bin/cat /sys/class/input/input$n/name 2>/dev/null) \
   ev=$(/bin/cat /sys/class/input/input$n/capabilities/ev) abs=$(/bin/cat /sys/class/input/input$n/capabilities/abs) \
   key=$(/bin/cat /sys/class/input/input$n/capabilities/key)"; done'
ssh root@$S '/bin/cat /sys/class/graphics/fb0/virtual_size /sys/class/graphics/fb0/bits_per_pixel \
   /sys/class/graphics/fb0/stride; /bin/ls /sys/class/leds; /bin/cat /sys/class/ubi/ubi0_0/{usable_eb_size,reserved_ebs,data_bytes}'
ssh root@$S '/bin/df /data; /bin/du -s /data/lucina/*; /bin/wc -c /data/lucina/logs/panel.log'
ssh root@$S 'cd /data/lucina/apps; tot=0; un=0
  for f in *; do [ -f "$f" ] || continue; sz=$(/bin/wc -c < "$f"); \
    n=$(/bin/grep -l "^file $f " /data/lucina/update/staged/*/update-record 2>/dev/null | /bin/wc -l)
    echo "$f $sz $n"; tot=$((tot + sz)); [ "$n" -eq 0 ] && un=$((un + sz))
  done; echo "TOTAL=$tot UNMANAGED=$un"'
ssh root@$S 'grep -c "frames that drew" /data/lucina/logs/panel.log; grep "frames that drew" \
  /data/lucina/logs/panel.log > /data/lucina/apptest/hist.txt; sha256sum /data/lucina/apptest/hist.txt'
ssh root@$S 'cat /data/lucina/apptest/hist.txt' > /tmp/hist.txt && sha256sum /tmp/hist.txt    # the two digests must match
ssh root@$S 'rm /data/lucina/apptest/hist.txt'
```

The last line is §31.4's gate arithmetic, and it is the one read that cannot be done on the handset — busybox `awk`
segfaults, so the 825,384 B extract (`36b58bc6…`, copied off with that digest matched at both ends, then deleted from
`/data` again) is tallied on the host by a throwaway `rustc --edition 2024` program that pulls the shipped `panel.rs` in
by `#[path]`. That last detail is not a convenience: a restated rank rule would let the tally and the suite disagree
about what `p90` means, and the whole point of the number is that it is the reader's.

The input masks come back as hex bitmasks printed most-significant-word-first; decoding them by eye is how a wrong
table gets published. Convert them — `int(mask, 16)` over the joined words, then test bit `n` against
`input-event-codes.h`.

The suites are the other half of keeping this honest: `startim1-glass.suite` pins the geometry and the frame numbers,
`startim1-appupdate.suite` pins the installed bytes and the record shape, `startim1-boot.suite` pins what survives a
reboot, and `docs/19` §19.5 keeps the date each row was last read off a real `.report`.
