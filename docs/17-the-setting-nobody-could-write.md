# 17 — The setting nobody could write, and the brightness that had none (2026-12-06, 11:30 → 11:45)

The owner's sentence, quoted as sent: **"fix the setting i also want to be able to fix the brightness"**. Two asks, and
the first one was not what it sounded like. The idle-minutes setting was not being ignored by the panel — it could not
be *written*. `crates/lucina-app-glass/src/screen.rs` has resolved the minutes as command line →
`/data/lucina/settings/screen-off` → built-in default since serial 15, and it still does exactly that; what
`docs/15-360-dp-and-a-glass-that-goes-dark-by-itself.md` § 15.1 published was only the flag, which is part of how the
next line stayed invisible for two serials. On the handset, the middle step has never existed. The second ask was real
and new: serial 16 (`docs/16-the-standby-light-that-stayed-on.md`) gives the lamp one answer, 255 lit and 0 dark, and
there was no way to ask for anything in between.

Both shipped as **serial 17** through `docs/13-an-app-update-system-that-never-writes-flash.md`'s route — into `/data`,
no partition written.

## 17.1 No part of the boot makes the settings directory

The handset, at 11:38, with the panel running:

```
# ls -la /data/lucina/settings
ls: /data/lucina/settings: No such file or directory
```

Nothing creates it. `grep -n settings boot/startim1/init.sh` returns nothing at all, and the two places that prepare the
data partition make `/data/lucina/logs` (line 787) and, in the panel's own branch, `/run/lucina`, `/usr/share/fonts`
and `/data/lucina/logs` with a font symlink (line 891) — so "make the directory before you write into it" is the rule
everywhere except here. The ramdisk is rebuilt on every boot and only the data partition survives, so that
directory would have to be created by something, and nothing was. `echo 2 > /data/lucina/settings/screen-off` from ssh
fails with "No such file or directory" — which is exactly what "the setting does not work" looks like from the end where
somebody is typing.

This is the kind of bug a passing unit test cannot see. `the_flag_beats_the_saved_setting_and_both_beat_the_default` in
`screen.rs` builds a temp tree whose settings directory its fixture creates first, then checks that a number in it wins
over the default. That test is about the resolution order, and it is correct, and the feature still never worked on the
device: the missing piece was the directory, not the reading.

## 17.2 The panel makes its own control panel

`Glass::publish` creates the settings directory and writes the two files that are **not there yet**, with the values
this panel is actually running, then says what it made. A file that already exists is never touched: that number
belongs to whoever wrote it, and a panel that resets the owner's brightness on every boot would be a worse bug than
the one it replaced. Where there is no writable `/data` — a build host — the directory cannot be made, so nothing is
written and nothing is said; absent is not an error here either.

```
panel: screen: /sys/class/graphics/fb0/blank takes 4 and 0, /sys/class/leds/lcd-backlight/brightness out with it at 100 %, dark after 60 s idle, lit again by input
panel: wrote screen-off=1 brightness=100 to /data/lucina/settings
```

So the control panel of a handset with no settings app is now a directory that exists, holding two numbers that are
already the live ones, and the way to change them is the way that was always documented.

## 17.3 The brightness, as a number and not a guess

`brightness` is a **percent of the node's own ceiling**, applied in `screen.rs`:

* The ceiling comes from `/sys/class/leds/lcd-backlight/max_brightness`, read at open (255 on this handset). A panel
  whose led class tops out at 20 gets percentages *of 20*, rather than a value the kernel would silently clamp for us.
  The constant 255 is a fallback for a node that cannot be read, not the rule.
* The setting is clamped to **1..100**. The bottom of the scale belongs to standby, not to a setting that would leave a
  lit panel nobody can see, and so `echo 0` means "as dim as a lit glass gets", not "dark".
* Standby still owns 0 exactly as `docs/16` left it: the panel writes 0 on the way down and the **setting** on the way
  back up — not 255. A wake returns the glass to whatever the owner asked for.
* A change made while the glass is dark is remembered and applied at the wake instead of written then. A dark glass is
  a glass nobody is looking at, and a write into it is a blink in the black.
* Both files are re-read on the loop's existing one-second latch, so writing one from ssh changes the glass inside a
  second with no restart, and the log says the line only when something actually moved. `reconfigure` is asked *before*
  the idle tick, so a deadline that just changed is the deadline that same pass is measured against.
* `--brightness N` joins `--screen-off N`. A knob named by a flag is **pinned** to that flag for the run — the file
  cannot move it underneath the person who typed the flag — and a knob nobody named follows the file. Neither flag
  accepts a non-number: it exits 1 instead of quietly starting a handset that never sleeps.

The number in the log is the number to type: `panel: brightness 40 % (102/255)` says both the setting and the register
it produced.

## 17.4 Serial 17

| | serial 16 | serial 17 |
| --- | --- | --- |
| commit | `877e5ad9a` | `9130099b5` |
| binary | 3,146,388 B `29f97efbd1fb252b…` | 3,160,908 B `1a96a9679c0a66c9…` |
| bundle | 3,147,216 B `ab7ede4ae00fc4f8…` | 3,161,736 B `4a6e4964195a8526…` |
| version | `2026.12.06-16` | `2026.12.06-17` |

The full binary hash is `1a96a9679c0a66c9db68f7a88564bbb34e1075d2fc492423a3e39ea1c053f714`, **identical on host and
handset**, and the bundle is `4a6e4964195a85264ae41b67b65220de8bbea64815c201ba402e40fa76c608b8` — one member, signed
with the project release key, no partition member, pushed and installed by `lucina-appupdate push --install`, which
re-hashed it on the handset before staging (`confirmed on the handset: 4a6e4964…`), installed it atomically and
restarted what it replaced (`state: serial 17 (from 16)`, `restart lucina-app-glass pid 7416: restarted by supervisor
(pid 10471)`). The rollback for 16 is in the updater's `previous/`, and its hash is what the table says.

The three `--preview` renders are byte-identical on host and handset **and identical to serials 14, 15 and 16**:
`0ee74866cf20fecc…`, `9340e245d01e1b53…`, `bff9d39ade5eb255…`. A change to two sysfs nodes and a directory must not
move a pixel, and those three hashes are how that is shown rather than asserted.

## 17.5 The hardware verification

The panel kept running throughout — no restart between the write and the result — sampled at 2 Hz over ssh, with the
device's uptime clock in the left column:

```
# echo 40 > /data/lucina/settings/brightness
42433.3  node=102 pin=hi      # 0.5 s after the write (the sampler sleeps before each read): 40 % of 255, glass lit
panel: brightness 40 % (102/255)
# then, untouched, timed from the start of that watch rather than from the boot:
+42 s    node=0   pin=lo      # standby: panel down, lamp out (docs/16 unchanged)
# touch 160,240 on event1:
         node=102 pin=hi      # back to the setting, not to 255
```

`/data/lucina/settings/brightness` reads `100` and `/data/lucina/settings/screen-off` reads `1` now — the 40 above was
a demonstration, and it was undone the same way it was done. One more round, taken last, is the better proof of the
rule in § 17.3 that a change made in the dark waits: with the glass already dark (`node=0`, `pin=lo`),

```
# echo 100 > /data/lucina/settings/brightness
panel: brightness 100 % (255/255)      # the intent is said, and nothing is written
         node=0  pin=lo                # 1.5 s later: still dark, still no blink in the black
# touch 160,240 on event1:
panel: screen on by input
         node=255 pin=hi               # and the pending level lands with the wake
```

Both directions are therefore measured rather than asserted: a setting written while lit reaches the node inside a
second, and one written while dark waits for something to wake the glass. The command line of the running panel is
`/data/lucina/apps/lucina-app-glass --panel /dev/fb0` — no flags — read out of `/proc`, which is what makes the files
authoritative on a handset rather than a default fighting a launcher.

## 17.6 Not claimed

* **A quarter of the register is not a quarter of the light.** 40 % of a 0..255 led-class value is what was written;
  the charge pump's curve is unmeasured, and no working photometric instrument exists on this handset
  (`docs/16` § 16.4 — the light sensor faces outward and the current reader is pinned). "Dimmer" here means a smaller
  number on a node and a `gpio-96` level, not lumens.
* **Nobody looked at the glass for this either.** The owner reported the bug; the evidence for the fix is the node, the
  pin and the log.
* **The boot sequence still does not make the settings directory.** The panel does. A handset whose panel never starts
  therefore still has nothing to edit — moving this into `/init` is a `boot` partition write, which needs the owner's
  word naming that partition and is not done (`docs/15` § 15.7).
* **A pinned flag and a file can disagree, silently.** `--brightness 20` in a launcher means
  `/data/lucina/settings/brightness` is read and then not used. That is a deliberate rule, stated in `Options`, and it
  is not checked for: the log prints the pinned value once at startup and says nothing more about the file.
* **The wake returns what the panel *asked* for, not what the driver accepted.** The node reads back its own cache
  (`docs/16` § 16.5), so a driver-side clamp would be invisible from here.
* **Two settings is not a settings app.** There is no UI on the glass for either number; the panel's staged-update card
  is the only thing on screen that a finger changes.
