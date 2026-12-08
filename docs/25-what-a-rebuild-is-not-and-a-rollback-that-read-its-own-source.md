# 25 — What a rebuild is not, and the rollback that was reading its own source (2026-12-08)

Two instructions in one sentence from the owner: *"fix those then"*. The list was the update suite that had quietly
stopped describing the phone, two test fixtures that a cleanup of mine had deleted, and a rollback defect that had
been parked for two days with a written reason.

One of the three turned out to be impossible, and the measurement that proved it is the more useful half of this
page. The other two are fixed, and the fix found a second bug that had never been seen because the first one always
stopped the code before it got there.

**Nothing on this page writes a NAND partition.** Everything is files under `/data/lucina`, and `docs/10` is the
document about why the flash is not reachable from here.

## 25.1 A bundle is deterministic; a binary is not

The plan for the lost fixtures was to rebuild them from the commits that cut them, and to validate that recipe on a
serial whose installed bytes were known. Serial 19's payload is `3,164,196 B`, sha256 `c78ce50cb2aaef33…`. The
recipe is in the repository, the target is pinned, the profile is checked in. Two builds from the exact commit:

| profile | size | sha256 | against the installed bytes |
|---|---|---|---|
| `diana` — `opt-level = "z"`, `strip = true` | 1,558,740 | `b009d38674d71045…` | less than half the file |
| `release` — unstripped (`file`: *statically linked, not stripped*) | 3,164,184 | `2b561ee57367c8f2…` | **12 bytes short** |

Twelve bytes looks like padding, so the two files were compared byte by byte: **386,047 differing bytes, the first at
offset `0x20`** — inside the ELF header, before a single byte of program. `0x20` is where the section layout lives.
This is not a version string baked into a `.rodata` blob and it is not a timestamp. It is a different compilation of
the same source with the same profile name, from a toolchain nobody recorded.

So the rule the plan assumed does not exist. **`make` is deterministic and a rebuild is not**, and that is the whole
difference between a bundle and a binary. The bundle is a container: given the same payload files and the same
record, it produces the same bytes, which is why the rebuilt serial-19 bundle hashes to the digest published for the
original in `docs/18` — signature included, because the signing here is deterministic too. The payload inside it
depends on a compiler.

What that costs is stated plainly: **serials 17 and 18 are unrecoverable.** Their payloads existed only on the
handset, in `update/staged/<n>/` and in `apps/`, and every copy was overwritten by a later install or removed by the
cleanup. What can be produced today is a release that never existed, stamped with a serial that did. In a suite whose
entire purpose is that an installed identity can be re-stated afterwards, that is a forgery, so it was not done:
**no bundle in `update/incoming/` claims a serial it cannot prove.** The refusal cases use serial 19, whose bytes
survived, and the case says so.

The retraction that goes with it: the previous version of this project's notes said the rebuilt serial-19 bundle
was *"a fixture, not the artifact"*, on the assumption that re-signing produced new bytes. It does not. The file is
the artifact, rebuilt rather than recovered, and the sentence was written without comparing the two digests.

One door this leaves open, and it is the right door: **the installed bytes can be carried forward.** The running
release's payload was read back off the handset and hashed — `3,205,728 B`, `af0fd89a3950ee5e…` — so the next
bundle can ship those exact bytes for the app it does not change. A release whose identity depends on an
unreproducible build is not a reason to invent one.

## 25.2 What `previous/` held, and what the tool claimed about it

Before touching the installer, the handset was read instead of remembered:

```
$ /data/lucina/apps/lucina-appupdate status          # serial 24
installed serial 24 version 2026.12.06-24 date 2026-12-06T20:16:54Z
previous serial 23 (bytes in apps/previous)
$ sha256sum /data/lucina/apps/previous/lucina-app-glass
af0fd89a3950ee5e5e31566d043d5a16b0e1af86924a01368f5d163c58fb27b9      <- serial 24's own bytes
$ /data/lucina/apps/lucina-appupdate rollback
lucina-appupdate: lucina-app-glass: `previous/` holds af0fd89a…, the record for serial 23 says
36bc31970880fd2d…; nothing restored                                   (rc 1)
```

The backup slot held **the release that was running**, while the state file named serial 23. And `update/staged/23/`
was there the whole time, holding exactly the bytes that serial's record names. **The way back had not been lost.
The verb refused to use the copy it had**, because it looked in one directory and took its expectations from a
number in another file.

`status` is how this went unnoticed for two days. That second line printed a fact it had never checked: the serial
came from the state file, the parenthesis was prose, and together they read as a verified capability. `rollback`
was described in three places in this repository as "the previous bytes kept beside each app" — true as a design,
untrue as a state, and nothing on the phone was asked.

## 25.3 Two bugs, one of which was invisible because of the other

`crates/lucina-appupdate/src/install.rs`, in the order they were found.

**The slot is trusted; the bytes are not.** `rollback` read `apps/previous/<name>` and compared it against the
record of the serial the *state* file named. One install that dies after its backup phase — the backup is taken
before the renames, and a failure is not undone — and the two disagree forever. The guard is correct and the source
was wrong: the same bytes the record describes can sit two directories away.

**It then read its own source after overwriting it.** Pass two, per file: hash the running target, write those
bytes into `apps/previous/<name>`, then copy the restore source into `.new` — and for a file restored from the
backup, **the source is `apps/previous/<name>`**. It overwrites its own input before reading it. Had the slot ever
held the right bytes, `rollback` would have restored the release that was already running and printed
`restored lucina-app-glass`. The mismatch guard above stopped every run before reaching this code, which is the only
reason it was never observed on a handset: **a defect that fires earlier can keep a worse one warm.**

The fix is one function and an ordering:

* `source_of()` answers *where do the proven bytes live* — `apps/previous`, or the staged copy of the target
  serial, or neither — by hashing both candidates against that serial's record. No location is trusted on its own,
  the same pattern as the refused bundle kind in `docs/13` § 13.1 and the suite's refusals in `docs/19` § 19.2.
* `rollback()` proves everything, **parks each restored file in its `.new` sidecar, and only then takes the
  backup**, so the write cannot eat the read.
* `rollback --check` prints `would restore <name> from <source>` and `rollback to serial <n> is proven: <k>
  file(s)`, and writes nothing — so a phone can be asked what it could go back to without being moved.
* `status` now computes its answer: `rollback: serial 24 restorable from apps/previous`, or `… from its staged
  copy`, or `… is not restorable, <file> does not hash to its record`. The state file's number is a claim that
  gets hashed, and the prose line says *"bytes claimed by apps/previous"*.

Three tests exist that did not: the clobbered-slot restore from the staged bytes, the dry run that leaves `apps/`,
`previous/` and the state file byte-identical, and all three `status` verdicts. **58 crate tests pass, up from 55.**
There had never been a test that executed `rollback` to success — which is how both bugs survived a suite that
reported it as parked.

## 25.4 Serial 25, and both directions on hardware

`diana-25.star1`: **3,841,542 B**, sha256 `f9d1f84fd79e5e8b…`, signed by the release key `1917f5ee6197c1fd`
(`docs/05`), two members — `lucina-app-glass 3205728 af0fd89a…` (the installed bytes from § 25.1, unchanged) and
`lucina-appupdate 634892 24300c29…` (the fix; 483,880 B smaller than the unstripped 1,118,772 B binary it
replaced). Pushed over the cable with `cat`, confirmed at both ends, staged, installed:

```
state: serial 25 (from 24), date 2026-12-08T10:22:44Z, pending marker removed
$ lucina-appupdate rollback --check
would restore lucina-app-glass from apps/previous
rollback to serial 24 is proven: 1 file(s)                                            rc 0
$ lucina-appupdate rollback
restored lucina-app-glass ; state: serial 24 (from 25) ; rc 0
$ lucina-appupdate status
previous serial 25 (bytes claimed by apps/previous)
rollback: serial 25 restorable from apps/previous and its staged copy
$ lucina-appupdate install --serial 25
installed lucina-app-glass (3205728 bytes) ; installed lucina-appupdate (634892 bytes) ; state: serial 25 (from 24)
```

The state file on the handset ends at `serial 25`, `from 24`, `date 2026-12-08T10:23:21Z` — the timestamp of that last
install, not the first one, which is what the block above shows.

*1 file* because serial 24's record names only the glass — that release carried one member — so rolling back never
touches the updater, and the fixed binary stayed on the phone through both directions. The handset ends on serial
25, and `apps/previous` now holds bytes that match the serial the state file names.

Not claimed: the missing-from-both-sources path is unit-tested, not exercised on the handset, and no rollback has
been run against a bundle carrying this program *and* another app, because the phone's history contains no such
pair.

## 25.5 A suite that cannot go stale, tested by making it stale

The rot this page starts with was not a wrong assertion; it was a file full of right assertions about a release the
phone no longer ran. The suite pinned serial 19 while the handset ran 24, and every case passed, because each one
read the pins instead of the device. `docs/19` § 19.2's rule — a suite is evidence about *these* bytes — had been
satisfied by a file describing history.

The fix is a first case that is a relation rather than a value:

```
case "the pins in this file are the release the handset is running"
  run /bin/grep "^file lucina-app-glass [0-9]* ${sha-run}$" ${state}
  exit 0
end
```

Anchored at both ends, because `serial 25` appears in prose a file could satisfy by accident; the only line that
ties a pin to the running bytes is the one that names its digest. It is a `grep` exit status rather than an `out`
step so that the failure is the command's own, and it runs before anything is allowed to describe the device.

Then it was tested by sabotage, because a guard that has not been seen to fail is decoration. The same case with
the pin set to 64 zeros, against the same phone:

```
  ok   run /bin/grep ^file lucina-app-glass [0-9]* 0000…0000$ /data/lucina/update/state  exit 1 — (no output)
  FAIL exit 0  the last command exited 1, the suite expects 0
driftcheck: 1 cases, 2 steps in 0 s — 0 pass, 1 FAIL
```

Final run on the handset, with the serial-25 updater answering:

| suite | result |
|---|---|
| `startim1-appupdate.suite` | **9 cases, 50 steps — 9 pass, no known-fail** |

Up from 8 cases / 37 steps / 7 pass / 1 known-fail. The parked case is now *"the release before this one is
restorable, and the dry run says from where"*.

## 25.6 What this changes for the project

* **Never treat a rebuild as a recovered artifact.** A release's identity is the payload that was installed, not the
  commit it came from. Keep the payload, or say the release is gone — and do not stamp today's bytes with yesterday's
  number. `update/staged/<serial>/` is the archive; `docs/11` is why, and this page is the exception that proves it.
* **A report line that is not computed is an assumption.** `status` printed a rollback it had not verified. Any
  sentence in this project's tools that describes state must hash something, and `--check` exists so that asking a
  question never changes the answer.
* **A `known-fail` must be an observation, not a design note.** The parked case described the mechanism, and the
  mechanism had moved on: two bugs, not one, and the second unreachable until the first was fixed.
* **Pinned suites need a relation.** Pin digests for specificity, and pin *one* equality against the device for
  truth. Without the second, the first gets greener as the world moves.
