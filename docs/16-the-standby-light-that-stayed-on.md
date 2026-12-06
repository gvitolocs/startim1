# 16 — The standby light that stayed on (2026-12-06, 11:00 → 11:20)

The owner's sentence, quoted as sent: **"when standby bakllight is not off but screen is dark"**. That is the whole
bug report, and it was right. `docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.1 had just established
that writing `/sys/class/graphics/fb0/blank` runs `mipi_hx8357_lcd_off` (160 ms) and `0` runs `ili9487 reset` plus
`mipi_hx8357_lcd_on` (430 ms), and serial 15 ships that as the standby mechanism — and in the same breath this repo
states, in four places, that there is no backlight to leave on. There is. It is on a node, it is a real lamp, and
`blank` does not touch it. Twenty minutes of reading the running kernel settled it; the fix shipped as **serial 16**
through `docs/13-an-app-update-system-that-never-writes-flash.md`'s route — into `/data`, no partition written.

## 16.1 The four passages that said the opposite

All four are corrected in this repo by the same change that ships the fix, and it is worth being precise about which
half of each was measurement and which half was the step that was not licensed:

* **`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.1, third bullet:** "**There is no backlight.**
  `/sys/class/backlight` does not exist, and `/sys/class/leds/lcd-backlight/brightness` accepts writes and keeps them,
  and changes nothing on the glass." Three claims, and the first two were the empty directory read as a missing
  feature: `/sys/class/backlight` **exists but is empty**, the writes were kept *because the node works*, and "changes
  nothing on the glass" was an inference from pixels.
* **`docs/08-wifi-and-panel.md` § 8.1, end of the blackout paragraph:** "The backlight is not what went off; the panel
  is." Right about that blackout — the last-close `lcd_off`, with `brightness` genuinely still `255` — wrong as a
  general rule, because the lamp is fed straight through a blank.
* **`README.md`, the "Dimming the panel" bullet under *What does NOT work*:** the same two claims. What is genuinely
  unavailable is a *level*; the light itself is available.
* **`AGENTS.md`, rule 9:** "there is no backlight (`/sys/class/backlight` does not exist, and
  `lcd-backlight/brightness` writes change nothing)". The dangerous one — an agent-facing rule whose effect is that
  every future session declines to look.

The measurement that misled all four is the one recorded in `docs/08`: during the last-close blackout,
`/sys/class/leds/lcd-backlight/brightness` read `255` of `255` and the glass went dark. That says the *panel* went
off, which is correct. It does not say the lamp is not a lamp, and reading `255` off an attribute is not evidence
about a photon. What was needed was a file that reports the pin and a person who could look at the glass.

## 16.2 How to read the running kernel, when there is no `/dev/mem`

The question "does `lcd_off` touch the backlight?" is answerable from the code, and the code is the running kernel —
which is what is disassembled here rather than `firmware/Image.raw` (`docs/06-drivers.md`'s recipe applied to live
memory instead of to the copy on disk). The ramdisk ships no `/dev/mem` node, but `CONFIG_DEVMEM` is on, so one can
be made:

```sh
grep ' t mipi_hx8357' /proc/kallsyms
#    c0278678 t mipi_hx8357_lcd_off          c02788bc t mipi_hx8357_set_backlight

mknod /tmp/mem c 1 1                     # the node does not exist; the support does

# virtual -> physical on this kernel:  - 0xC0000000 + 0x00200000
# (System RAM starts at 0x00200000 per /proc/iomem), so 0xc0278678 -> 0x00478678

ssh root@… 'dd if=/tmp/mem bs=1 skip=<phys> count=576 | base64 -w0' | base64 -d > lcd_off.bin
arm-none-eabi-objdump -D -b binary -m arm --adjust-vma=0xc0278678 lcd_off.bin
```

`--adjust-vma` is what makes the branch targets readable: the disassembly then prints absolute addresses, and each
`bl` is named by the nearest preceding symbol in `/proc/kallsyms`. `skip=` wants the physical address, and `bs=1`
with `count=576` is the honest slow way to pull a function's bytes across SSH without a block size to get wrong.

What `mipi_hx8357_lcd_off` turns out to call: `printk`, `dev_get_drvdata`, a semaphore down/up, `mipi_dsi_cmds_tx`
twice (two DSI commands), one indirect call through the panel structure, and a loop of ten `__const_udelay`s. That
is the whole list. **It does not call `mipi_hx8357_set_backlight`** — and `mipi_hx8357_set_backlight` is the only
function in that driver that calls `__gpio_set_value` (three of them, with `__const_udelay` between) — and neither
does `lcd_on`. So the panel controller is commanded down and the lamp is not part of that path.

The caveat belongs with the recipe, because it is how this method lies: **nearest-symbol resolution misattributes a
call that lands in a gap where local (static) symbols live**, since those are not in the list it resolves against.
An earlier pass over a different function produced nonsense like `msm_fb_remove+0x1c` for a branch into such a gap.
A call list from this recipe is only trustworthy where it is short and every name in it is a real global — which is
the case here, and is the reason the negative result was not left to stand alone.

## 16.3 The witness: `gpio-96 (lcdc_bl_en)`

`debugfs` is mounted (`none /sys/kernel/debug debugfs rw,relatime`), and `/sys/kernel/debug/gpio` lists the backlight
as **`gpio-96 (lcdc_bl_en)`** with its level. On a handset whose sysfs reports nothing useful about the glass — the
same silence as `docs/08-wifi-and-panel.md` § 8.1's blackout, where `blank` reads empty and `state` reads `0` — this
is the first file found on this device that says what the lamp is doing at all.

Read with the panel process stopped, so that nothing was drawing behind the measurements:

| what was written | `brightness` | `gpio-96` | reading |
| --- | --- | --- | --- |
| `4 > blank`, glass lit before it | 255 | **out hi** | the lamp burns through a blank |
| `0 > brightness` | 0 | out lo | the node is the lamp, not a placebo |
| `4 > blank`, `0 > brightness`, `0 > blank` | 0 | **out lo** | `lcd_on` does not re-arm a lamp that was put out |
| `0`, then `255`, sampled at +0.05 s | 255 | out lo | the pin lags a write by ~0.1 s |
| the same, sampled at +0.1 s and later | 255 | out hi | it lands |
| `0 > brightness; 255 > brightness` back to back, settled | 255 | out hi | one write per edge is enough |

Rows one and two together are the finding: the node drives the pin, and `blank` does not. Row three says the two
knobs are independent in the other direction too — bringing the controller back up does not bring the lamp back, so
whatever darkens the glass has to put the lamp out itself, and whatever lights it has to feed it. Rows four and five
are the reason row six was almost misread, and that is its own section below.

## 16.4 The instruments that do not work here

* **`/sys/class/backlight` exists and is empty.** That is what "there is no backlight" was really seeing, and it is
  also the reason the brightness lives under `/sys/class/leds/lcd-backlight/` as an *leds* device rather than as a
  backlight device. An empty directory reads as a missing feature; it is a driver that registered one class and not
  the other.
* **The light sensor is blind to the glass.** `/sys/devices/platform/stk-oss/lux` returns 159–160 lux for every
  state tried, including a glass painted white with `brightness=0` — it faces outward, so it measures the room.
* **The current does not move.** `battery/current_now` sits at ~215 whatever the glass does, so it cannot be used to
  see the lamp at all.
* **The register behind the lamp refuses to be read.** The `led-gpio-pdm` block at `0xa9d00040` (present in
  `/proc/iomem`) gives "Bad address" to a `/dev/mem` read, so the pin state cannot be taken from the hardware
  register side.

The witness that worked was a person looking at a phone, and then a gpio file. Worth writing down as the method for
this device: on the StarTim the panel's own attributes report nothing about the panel, the sensible-sounding class
directory is empty, and the two telemetry sources are a sensor pointed the wrong way and a counter with too little
resolution. The kernel's text and `/sys/kernel/debug/gpio` are the two things that answer honestly.

## 16.5 The write that looked swallowed and was only slow

The first pass at the last two rows sampled **in the same breath as the write**, and saw `brightness=255` with the
pin still `lo` after a rapid `0`-then-`255`. That looked like a much more interesting defect: the led class caching
its value and swallowing the second write, which would have lined up exactly with the older finding that *the
backlight re-arms on a change only*, and would have justified keeping a pending-intent queue and spacing the writes
about 1.5 s apart.

It justified neither. With the sample taken after a settle instead of immediately, every sequence reaches the pin
(row six: `0` then `255` back to back, settled, lands at `out hi`), and the `lo` in row four is simply the ~0.1 s lag
of the pin behind the attribute. The spacing machinery — the queue, the timer — was written, measured against this,
and deleted before the commit. **What ships is one write per transition.**

This is the part of the twenty minutes worth keeping: the false conclusion was produced by a correct tool used with
too little patience, and the only thing that separated it from the true one was moving the sample later. A lag of
0.1 s is invisible if you look at t=0, and turns into a nonexistent kernel bug if you do.

## 16.6 What shipped: the glass now owns two nodes

Commit `877e5ad9a`, in `crates/lucina-app-glass/src/screen.rs` — the same seam `docs/15` § 15.1 introduced, so the
timing rules are still the proved `lucina-standby` ones and this crate still only translates decisions into writes.

* `Paths` gains `lamp` = `/sys/class/leds/lcd-backlight/brightness`, with `LAMP_ON` = `255` and `LAMP_OFF` = `0`.
* `Glass` gains `lamp_present`, `lamp_lit`, `lamp_trouble`, beside the existing `present`.
* `Glass::set` writes the blank node and then moves the lamp to match, **in both directions**. Out goes *after* the
  controller is down, so the room goes dark once instead of showing a blanked grey panel for the interval; in goes
  *after* the 430 ms of `ili9487 reset` + `lcd_on`, so a wake reveals the picture rather than revealing the driver
  coming up.
* `lamp_to` keeps the same rule the blank node already runs by: **never write the same state twice**. One write per
  edge, per row six above.
* A lamp that refuses its write clears `lamp_present` and records one line of `lamp_trouble`, and **does not touch
  `present`**. That separation is the point: a panel that cannot be dimmed must still be switchable, because `Idle`
  stops drawing for `dark` and only the panel gets to decide that. Losing the lamp is a report, not a downgrade of
  the standby feature.
* `Glass::open` probes both nodes, and lights a lamp it finds out under a glass that is not dark. Drawing into a
  screen nobody can see is the one failure this seam must not have, so the boot-time assumption is not trusted:
  whatever state the previous process left is corrected on open.
* `Idle::lamp_trouble` forwards the line once, and `panel.rs` prints it.

The status line at startup, as shipped:

```
panel: screen: /sys/class/graphics/fb0/blank takes 4 and 0, /sys/class/leds/lcd-backlight/brightness out with it,
dark after 60 s idle, lit again by input
```

Four tests added in `src/screen.rs`, which brings that file to **15** (the crate's suites are 23 + 19 + 18), all
against temp dirs and `/nonexistent` like the ones before them: the lamp goes with the panel and returns with input;
it is written once per change; a lamp that refuses costs the blank knob nothing; a lit glass with its light out gets
the light back. `scripts/check-fast` was run for both commits on the way: 0 failed, 5 skipped.

## 16.7 Serial 16, and what proves the pixels did not move

| | serial 15 | serial 16 |
| --- | --- | --- |
| commit | `3a842ec46` | `877e5ad9a` |
| binary | 3,145,120 B `ce7668f814122233…` | 3,146,388 B `29f97efbd1fb252b…` |
| bundle | `bf046e4540920650…` | 3,147,216 B `ab7ede4ae00fc4f8…` |
| version | `2026.12.06-15` | `2026.12.06-16` |

The full hashes: binary `29f97efbd1fb252ba526731253f5c2f1796866ac5c6f7b456cdac6610c3553b6`, **identical on host and
handset**; bundle `ab7ede4ae00fc4f8a3979a3bccd20b2e2823ab827b34de09e0289d6f6dec7fe5`. Signed with the project release
key `1917f5ee6197c1fd`, installed by `lucina-appupdate push --install`, which re-hashed the bundle on the handset
before it staged anything (`confirmed on the handset: ab7ede4a…`), installed it atomically and restarted the panel
(`restart lucina-app-glass pid 6567: restarted by supervisor (pid 7416)`). `state: serial 16 (from 15)`, and the
rollback for 15 is in `/data/lucina/apps/previous/`. Nothing wrote a NAND partition; everything is in `/data`.

The three `--preview` renders are byte-identical on host and handset **and identical to serial 15's**:
`0ee74866cf20fecc…`, `9340e245d01e1b53…`, `bff9d39ade5eb255…`. That is the proof worth having here — a change to
standby behaviour that touches no pixels shows up as the same three files, so nothing about the lit page was disturbed
on the way to fixing the dark one.

## 16.8 The hardware verification

Panel unattended, started the way `/init` starts it, sampled at 1 Hz and reported only when the pin changed:

```
t=41s  pin hi->lo   brightness=0   [41121.963062] mipi_hx8357_lcd_off start  [41122.123238] mipi_hx8357_lcd_off end
       (dark spell, sampled again six seconds later: still lo)
       touch:160,240 on /dev/input/event1
t=+2s  pin lo->hi   brightness=255 [41173.323078] mipi_dsi_panel_power ili9487 reset
                                  [41173.603028] mipi_hx8357_lcd_on start  [41173.753068] mipi_hx8357_lcd_on end
panel: 589 frames dark so far
```

Three things line up in it: the kernel's `lcd_off` at the moment the pin falls and the `ili9487 reset` + `lcd_on` at
the moment it rises (so the ordering of § 16.6 held on hardware, lamp after controller in both directions), the
`brightness` node agreeing with the pin rather than merely having been written, and the pin holding `lo` six seconds
into the dark spell instead of drifting back.

The baseline for contrast is the same watch run on serial 15 an hour earlier: `blank` took `4`, dmesg showed
`lcd_off` in the same window, and `gpio-96` stayed **`out hi` for the entire 104 s**. Standby now costs the lamp as
well as the panel.

## 16.9 Not claimed

* **Nobody photographed the glass for this.** The evidence is the pin and the node. The owner's eyes are the better
  instrument, and they are what reported the bug.
* **A 1 Hz sampler cannot see a wake that lands in half a second.** The transcript shows that the light came back,
  and the two-second figure is "the next sample", not a measured latency.
* **The ~0.1 s lag means this instrument cannot tell a same-value write from a working one**, so the older finding
  that the backlight re-arms on a change only is *not* disproved here — and it is still why the boot path sleeps 1 s
  between the `0` and the `255`. § 16.5 narrows where that matters; it does not remove it.
* **`boot/startim1/init.sh` (the boot ramdisk script, lines ~589–602) still lights the lamp the long way round** and
  knows nothing about standby: it runs once before the panel starts, and `Glass::open` adopts whatever it left. That
  is deliberate for now — the boot sequence's own timing is measured and left alone — but it means the boot path and
  the panel path are not the same code.
* **The energy is inferred, not measured.** `battery/current_now` cannot see it (§ 16.4); "standby costs the lamp" is
  a statement about a gpio level, not about milliamps saved.
* **There is still no proven suspend on this handset**, so standby's `sleep`/`standby` timers stay `Never`: the panel
  puts its own glass out (§ 16.6), and the machine keeps running.
