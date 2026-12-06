# 13 — Signed app updates that never touch the flash (2026-12-06, 00:10 → 04:35)

The ask was an update system where we push and the person holding the phone installs, or we install over SSH. What
exists is `crates/lucina-appupdate` — 5,846 lines of `src` across ten modules, four dependencies (`ed25519-dalek`,
`sha2`, `base64`, and `lucina-bundle` for the container) — plus a card on the glass
(`crates/lucina-app-glass/src/update.rs`, 773 lines). Both transports were exercised against the live handset, and
**no NAND partition was written by any of it.** `recovery` still holds the build `docs/05-lucinaos.md` put there.

## 13.1 The bound, and why it is a crate and not a flag

**This program never writes flash.** It opens no MTD device, calls no `lucina-mtd` write, never runs `fastboot`, and
refuses any bundle carrying a member of `Kind::Partition` — in `make`, in `verify`, in `check`, in `stage` and in
`install`, *before a byte is written anywhere*. The only paths it writes are under the update root (`/data/lucina`
by default, `--root` to override): the apps in `apps/`, the staged copies in `update/staged/`, the state record in
`update/state`, the pending marker in `update/pending`, and markers in `/run/lucina`.

That is the whole reason this is a separate crate from the project's OTA updater, which downloads over HTTP, tries a
kernel with kexec and writes boot slots. This handset has no A/B pair to fall back to and its rootfs is a ramdisk
that comes back blank every boot (`docs/11`), so the **target** is files in `/data`, the **transport** is an SSH push
or a dropped bundle, and **the rollback is the previous bytes kept beside each app** in
`/data/lucina/apps/previous/` — a `mv`, not a rebuild.

The Partition refusal is tested rather than intended. `tests/bundle.rs::a_partition_member_is_refused_by_every_verb_and_writes_nothing`
drives `verify`, `check`, `stage` and `install` against a bundle carrying `("boot", Kind::Partition, …)` and
`("recovery", Kind::Partition, …)`, asserts the refusal names `boot`, says `partition member` and `writes no flash`,
and asserts it does **not** say `nothing is pending` or `unknown key` — which is how the test proves the guard speaks
*before* the pending-marker and signature checks rather than after them — and asserts the root tree is empty after
every verb. A second case stages a valid serial first and then installs the evil bundle, so the ordering holds even
when the handset already has something to install. The host side is closed off too: `--kind partition`,
`--partition boot`, `--alow-downgrade` (misspelled on purpose — silently ignoring a near-miss flag is how the wrong
thing gets installed) and `--member /dev/mtd3` are all unknown-option refusals, and a non-regular payload
(`/dev/null`, `/dev/mtd0`, `/dev/zero`) is refused — **a partition device cannot be named as an app**. The
line a real run prints:

```
kind: no partition member (2 installer, 1 config), and this program cannot write flash
```

Digests are per member, not per region: `a_flipped_payload_byte_fails_on_the_member_digest` flips one byte in each
of two members at the offsets the bundle header reports, loops over all four verbs asserting both the recorded and
the computed hash appear, and repeats for the second member — which is what shows a check cannot hide a swap in the
middle of the payload region.

## 13.2 The verbs

Host side, run from the port tree:

| verb | what it does |
|---|---|
| `make` | packs regular files into a `.star1` bundle — the payloads as `Kind::Installer` members, one signed record as the `Kind::Config` member `update-record` |
| `verify` | re-reads a bundle and reports kinds, digests and the signature verdict |
| `push` | copies a bundle to the handset over SSH and re-hashes it *there* |

Handset side, all taking `--root`: `check`, `stage`, `install`, `rollback`, `status`, `pending`, `agent`. Exit codes
are part of the contract: **0 did what was asked, 1 refused or failed, 3 nothing is pending** (so the glass can poll
`pending` cheaply). `agent` is the same binary in a poll loop — there is no second daemon — and it **never installs**:
it verifies what appears in `update/incoming/`, stages it and writes the marker, because putting a new binary over
the one on the screen and signalling the panel is a decision someone should be awake for. Everything the agent does
is reversible by deleting `update/staged/<serial>` and the marker.

`push` does not trust the transfer to have delivered what it sent: it writes a `.part` name, runs `sha256sum`
**on the handset** over that name, compares it with the digest computed here from the same bytes, and only then
`chmod`s and `mv`s into place. A transfer interrupted by a power cut fails the comparison instead of becoming a
staged update, and `install` re-hashes every member again before it replaces anything. The path of the updater to
run on the handset is **run, never replaced** — a push cannot update the thing doing the pushing; self-update goes
through a bundle like any other app.

## 13.3 Signing, and the format both ends agree on

Bundles are ed25519-signed with the project's **same signed-record format as its other boards**: UTF-8 text, one
field per line in a fixed order, the signature over every byte before the `sig` line, verified strictly against keys
baked into the binary — `keys/release.pub`, key id **`1917f5ee6197c1fd`**. The private half lives outside both
repositories and no output of this crate prints it. Unknown fields, repeated fields, a name containing `/` or `..`,
an over-large size and a serial not above the installed one are refused; `product` must be **`startim1`**, so a
bundle built for another board is refused here and not at install; and a member name longer than **23 characters** is
refused, because the container's `NAME_LEN` is 24 and the NUL has to fit — enforced at record-parse and push time.

A bundle whose record does not verify is refused at `check`, before anything is staged. **This is not the recovery's
OTA path and does not retry it**: `docs/09-adb-and-the-two-channels.md` and `docs/05-lucinaos.md` establish that the
stock recovery's signature check cannot be defeated with the AOSP test key. An update here replaces files under
`/data/lucina/apps`, which is where the boot starts the panel from (`docs/11` § 11.2).

## 13.4 The pending marker, and the drift guard that ties the two ends together

`stage` writes `<root>/update/pending`; the glass card reads it. **The two ends once disagreed and nothing caught
it**: the card parsed `seq=`, `board=`, `member=` and `commit=`, while the writer emitted `serial=`, `date=`,
`product=`, `version=` and `file=`. The card simply never appeared — and it appeared at runtime, on the device, not
in a test.

The writer's format is now the contract, pinned byte-for-byte by a golden file
(`tests/golden/pending`, 262 bytes, 6 lines, sha256 `addc1aa44691…`) that the *panel's* parser is tested against:
change the format on one side and the panel's build breaks instead of the card silently dying.

```
serial=17
date=2026-12-06T00:31:02Z
product=startim1
version=2026.12.06-1
file=lucina-app-glass 2989728 929712dd6ecc00605b7c3e4e1cde1f42…
file=lucina-timesync 353028 6a04629b10a2065c38f2545a8082877f…
```

(`serial=17` is the fixture's constant. The date is a *report*, never a rule: the handset's clock is not real until
`lucina-timesync` has run at boot (`docs/11` § 11.5), so the `serial` is what orders updates —
`crates/lucina-appupdate/src/clock.rs` says so in its own header.)

## 13.5 One replacement path, because the naive one corrupts a running program

`install::replace_file` is the only way this crate puts a file on disk: create `<dest>.new` **in the destination's
own directory**, write, `sync_all`, `chmod` while the name does not exist yet, `sync_all`, `rename` onto the target,
`sync_dir`; on any failure before the rename the temp is removed. Measured on the handset before it existed: a plain
overwrite left the **inode number unchanged** (1503006 before, 1503006 after), so a handle opened *before* the write
reads the new, shorter bytes through the old inode — for `/data/lucina/apps/lucina-app-glass`, that means corrupting
the text segment of the program painting the screen. The state writer goes through the same sequence
(`state::write_atomic`), `make --out` uses it because a person reuses that path, and the agent's bundle move uses
`replace_file`. What it costs is stated rather than hidden: **owner and group of the old file cannot follow**,
because that would need a `chown` this crate will not do. Everything under `/data/lucina` is uid 0 here and the panel
runs as uid 0, so nothing observable changes; a deployment with per-app users would set mode and owner at `make` time.

## 13.6 The install that killed itself

`install` restarts what it replaced. Measured on the handset with a bundle that carried the updater itself: the
install process matched its own replaced file, read its own argv, **killed itself and respawned itself running
`install` again** — which then found nothing pending. `install` returned as signal 143 (`SIGTERM`) with a stray
second install behind it, and the glass card maps any non-zero exit to "Update failed", so an update that had worked
reported a failure.

`restart::Skip` now keys on three things, all of them process identity and none of them command-line text: this pid;
every pid whose `/proc/<pid>/exe` resolves to the same file (a second copy — an agent loop, another SSH install); and
every ancestor of this pid, walked up the `PPid:` chain. Over SSH that chain is `install ← sh -c ← sshd ← /init`,
and killing the `sh` is what silenced the report a person was reading. Two details matter more than the design:

* The kernel writes **`PPid:`**, not `Ppid:`. A case-sensitive parser ends the ancestor walk at the first hop, and
  the guard then looks completely correct in a fixture.
* **A name is not an identity**: processes are excluded by exe-inode, never by matching argv text — the updater's own
  command line is `lucina-appupdate install` with no path in it, while a legitimate daemon may well name a replaced
  file in its arguments and *must* still be restarted.

The screen rule deliberately wins over the ancestor rule: when a person taps Install, the panel **is** an ancestor of
the install and **is** the screen, and it is meant to go — `/init` starts it again, so the `Installed` card may never
be seen and nothing depends on seeing it. A shell or an `sshd` has no such supervisor, which is the whole difference.
Host evidence: `cargo test --locked -p lucina-appupdate` → **71 tests, 0 failed, exit 0** (53 lib + 7 bundle + 2
pending + 7 record + 2), including `the_updater_never_signals_or_respawns_itself`,
`the_shell_that_launched_the_install_survives_and_argv_text_decides_nothing`, `a_process_is_ours_only_by_its_exe_path`
and `a_deleted_inode_still_resolves_to_its_target`.

The self-update case, from the handset after the fix, which is the line the whole exercise was for:

```
restart lucina-appupdate pid 24029: left alone: it is this install itself; not restarted, it takes effect the next time it is run
```

`install exit 0`, the file changed under it (`3654d084…` → `fefa1a88…`, 612,260 → 612,348 B),
`apps/previous/lucina-appupdate` holding the 612,260 B it replaced, `status` reporting the new serial with
`matches (this program: not restarted; it takes effect the next time it or \`agent\` is started)`, `pending` exiting 3,
and the panel still running through all of it. The older updater that was on the handset *before* that predates the
fix, so it was replaced by hand first — copy, `sha256sum` on both ends, `chmod 755`, `mv` — because asking a buggy
process to replace itself is not a test, it is a way to lose the tool mid-install.

## 13.7 What ran on the handset

Two bundles were built on the host and pushed to the live phone (`2,129,240 B` each, sha256 `15ec69cba160521aaa58…`
and `fafff79a14e066cb0722…`), carrying the armv7 panel and the updater. The panel logged
`update card -> #2, 2 files, waiting for the tap`, and the card's meta line reads `#2, 2 files` straight out of the
marker's `serial=` and its count of `file=` lines. `install` over SSH replaced the binary that was on the screen at
that moment **and the updater's own file**, left the previous copies in `apps/previous/` (`lucina-app-glass`,
`lucina-app-glass.optz`, `lucina-appupdate`, `lucina-shell`), and the panel came back under a new PID still painting
(`panel: 31800 frames in 4900.8 s (6.5 fps)` at that point — the rate `docs/14` is about).

**Five installs close the contract from both ends: serial 9 by tap, 10 over SSH, 11 by tap, 12 over SSH, 13 by
tap**, on bundles whose third member was the updater itself. The taps are the injected contacts of `docs/12` § 12.7 —
written into the handset's own `/dev/input/event1` and taken by the panel's real reader path, not a finger. The
tap-installed one, as the panel logged it:

```
panel: touch down at 240,642 dp, card took it
installed serial 13 version 2026.12.06-13 date 2026-12-06T04:35:57Z
state: serial 13 (from 12)
previous serial 12 (bytes in apps/previous)
pending: none
```

Two hours of that work went into reading the tap from the *receiving* end instead of the sending one, and the six
rules that came out of it are `docs/12` § 12.5.

## 13.8 `status | head -4` printed `Aborted` — the reporting path destroying the result

The updater's report was itself a hazard. On the handset, `lucina-appupdate status | head -4` printed its four lines
and then `Aborted`. Nothing had failed: the crate builds with `panic = "abort"`, `head` closed the pipe while the
fifth line was being written, `println!` panicked on `EPIPE`, and a panic *is* an abort on this board. The commands
that broke were reporting commands — the ones a person runs to find out whether an update worked.

Fixed in `crates/lucina-appupdate/src/lib.rs` with exported `println`, `print` and `eprintln` macros over one
unbuffered write (`write_to`), where `BrokenPipe` ends the process at 0 the way `ls | head` does: no `libc`, no
`unsafe`, no signal handler, in a crate that forbids the first two and keeps the second out of the install path. The
unbuffered write is the load-bearing part — buffered output notices a closed pipe at some later flush, possibly in a
different command's output. `eprintln` is not decoration: `install 2>&1 | head -1` aborted over the very error
sentence the person ran the command to read, and `--help | head -1` over the usage text (`print!`, which is not
line-shaped, hence the third macro). Verified on the handset: twenty runs each of `status`, `pending` and `--help`
through `head -1`, all three streams into the pipe — twenty lines each, no aborts, exit 0.

## 13.9 Not proven

* **Whether a tapped install survives its own panel restart is bounded by `/init`, not by this crate.** The card is
  right to expect not to be seen: the re-launch that brings the new panel up is the supervised start in
  `docs/11` § 11.7, which has never been observed actually re-starting a dead panel.
* **`agent` was not the route these installs took.** The five are `push` + `install` over SSH, or the card after a
  push; the agent loop is written and tested as a loop, and nothing here shows it running unattended through a
  battery pull and a boot.
* `lucina-shell` remains the untested fallback while the glass binary is installed (`docs/11` § 11.7), and the SIM
  driver is untouched by all of it.
