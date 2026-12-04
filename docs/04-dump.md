# 04 — Dumping the NAND

## Procedure (as root, via the diag/modprobe primitive)

1. Root: `tools/diagexp2.c` (see `docs/03-root-diary.md`). It writes `/data/local/tmp/r` and triggers it.
2. Put the dumper in the payload:
   ```sh
   #!/system/bin/sh
   /data/local/tmp/dump-rs > /data/local/tmp/dump.log 2>&1
   ```
3. `tools/trigger.c` (or any program that `execve()`s the `ff ff ff ff` file) starts it.
4. The dumper (`tools/dump.rs`, static musl ARMv7) reads `/proc/mtd`, opens `/dev/mtd/mtdN` (creating the node
   with `mknodat` if missing), and copies each partition to `/mnt/sdcard/startim-dump/<NAME>.bin`, with a
   `MANIFEST.txt` of `name size fnv1a64` and a `DONE` marker.

`/sdcard` is a symlink that can be permission-denied early after boot; `/mnt/sdcard` always works.

## Result

Readable and dumped: FOTA, cache, **boot**, system, userdata, **recovery**, flex, splash, misc, kpanic.
`FOTA` is entirely `0xFF`. `userdata` contains the owner's data — do not publish it.

Not readable from Linux: MIBIB, SIM_SECURE, QCSBL, OEMSBL1, OEMSBL2, AMSS, EFS2, APPSBL. Every read returns
0 bytes; `/dev/block/mtdblock7` returns `I/O error`. These partitions live in the boot/modem NAND region and are
not exposed by the apps kernel's `msm_nand` path. They would need LK-side or modem-side code to read.

## Hashes (sha256, host-side)

```
55c0245942abccef7bc44898e2b2d08940b85e3ffd00206921cb6c65d8a19beb  boot.bin       5,505,024 B
55050662864c3d9aa86154f51a4b3168e8f18f65bb48893b1ce4f979c8585681  recovery.bin   7,340,032 B
5f09bb02d1c525d70e9dec5bffb8c3f0b89d94cf1933a053b51a4fd038c28af7  zImage         3,535,780 B
7cc9973e41fe17ba92b8fa5456efa6e631256e8f39d09c8466f99a7949d6826e  Image.raw      7,844,076 B
5c8333fb920ea6818464306fd0ca7ed4ce5b31666f6761332886f4ad20275fcb  ramdisk.cpio.gz  161,194 B
```

`boot.bin` and `recovery.bin` are committed here. `system` (128 MiB), `userdata` (183 MB), `cache`, `flex`,
`splash`, `misc`, `kpanic`, `FOTA` stay on the handset/`nezopt` (`~/Projects/Lucina/startim/dumps/`) because of
GitHub's 100 MB file limit and because `userdata` is private.

## Re-verification (2026-12-04)

A second copy of the SD dump was pulled to the host (21 files, 563,085,717 B) with a host-side `SHA256SUMS`
covering all 18 partition files. `sha256sum -c` passes on every line: 10 partition files are non-empty and match
the live `/proc/mtd` sizes, and the other **8 are zero bytes** — the same boot/modem partitions that read as 0
from Linux. `boot.bin` and `recovery.bin` compare byte-for-byte against the earlier host dumps and against the
hashes above.

Two things this is **not**:

* Not a full verified backup. 8 of 18 partitions were never read, and `APPSBL` — which contains LK itself, and
  would settle the recovery signature question — is the biggest gap.
* The on-SD `MANIFEST.txt` is not a success manifest. It stops at `userdata` and omits `recovery`, `flex`,
  `splash`, `misc` and `kpanic` even though those files are present, and it writes `DONE` regardless of outcome.
  Never treat `DONE` as verification.

`md5sum` on the device returns permission denied for `shell`, so there is no device-side cryptographic
comparison: the two host copies plus the committed hashes are the whole chain.

## Sanity checks that were run

* `boot.bin`/`recovery.bin` start with `ANDROID!`; header parses (page 2048, kernel 0x35f3a4 @0x208000,
  ramdisk @0x1300000, tags 0x200100).
* The kernel in `boot.bin` decompresses (gzip at file offset 0x3f3e) to `Image.raw`, and `Image.raw` contains
  the exact build string `Linux version 2.6.38.6+ (buildsrv@lxdex2) ... #1 PREEMPT ... 2013`.
* `sys_setresuid` at `0xc00b4258` maps to `Image.raw` offset `0xac258` and disassembles as a real syscall.
