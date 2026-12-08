# 09 — Two channels, and the four bugs it took to get them (2026-12-05, evening)

Diana answers on **two independent shells** now: the handset's own vendor `adbd` on the USB cable, and our Rust
`sshd` over Wi-Fi. Both were proven on the live handset, and the logic that produces both is now inside the image's
`/init` rather than only in a script run by hand.

**The only NAND write in this section is the one at its end, `boot` only, and `docs/10` carries its evidence.**
Everything in §§ 9.1–9.6 was measured from the shell that already existed — SSH over the RNDIS cable — so it proves
the *behaviour of the boot logic*, not that the same logic runs from `/init` as PID 1. § 9.7, § 9.8 and `docs/10`
close that gap.

## 9.1 Why a second channel when the cable already has root

macOS ships **no RNDIS host driver**. Measured on the owner's Mac: the handset shows up as `283b:2054`, **no
interface is created and no `/dev/tun` appears**, so `<rndis-ip>` is simply not reachable from that host — the
console in `docs/07` and the panel/Wi-Fi work in `docs/08` are all unreadable there, not merely awkward.

This repo gives no addresses: `<rndis-ip>` is whatever the handset self-assigns on its RNDIS link, and you read it
off the device (`ifconfig usb0` over `adb shell`), not out of a document. Same for `<host-ip>` and `<wifi-ip>`.

`adb` is userspace libusb: no host driver, no interface, no address. It works on any host. So the cable channel got
a second transport not as another way to type commands, but as the only one that survives a host that cannot do USB
Ethernet at all.

## 9.2 adb on the cable — what was measured

The daemon is the handset's own, not a build of ours: **138,388 bytes, ELF32 ARM EABI5, statically linked,
stripped, sha256 `15d99b757dbcf66f…`** — the Android 2.3-era `adbd`. It is checkable in this repo:
`gzip -dc firmware/ramdisk.cpio.gz | cpio -id sbin/adbd && sha256sum sbin/adbd` gives that digest. Android's init
ran it as `service adbd /sbin/adbd`, which is why this vendor build has no `/system/bin/adbd`; the packer copies
that exact binary out of the vendor ramdisk into our `/sbin/adbd`, with `/system/bin/adbd` as the fallback, so the
channel needs neither `/system` nor any part of Android. The kernel side is in `firmware/Image.raw` too:
`adb_bind_config`, `adb_function_bind`, `adb_open`, the two misc devices `android_adb` / `android_adb_enable`, and
the interface string `starTIM1 ADB Interface` — so the adb function is the vendor driver's own, not something this
port added to the kernel.

Enabling the function changes what the host sees. The composition is set through
`/sys/class/usb_composite/<name>/enable` — that path, `usb_composite` and `android_enable_function` are all strings
in the committed `firmware/Image.raw` — and adding `adb` to `rndis` moves the product id:

| composition | PID | host interfaces |
|---|---|---|
| rndis alone | `283b:2054` | RNDIS only |
| rndis + adb | `283b:2055` | RNDIS control (class/subclass/proto `224/1/3`), CDC data (`10/0/0`), and `starTIM1 ADB Interface` (`255/66/1`) |

The host, with the columns that matter — and the serial substituted for `<serial>`, because it identifies one
physical handset rather than describing this one:

```
$ adb devices -l
<serial>   device usb:5-2
```

`adb shell` then reports **uid 2000**, hostname `lucinaos`, kernel `2.6.38.6+` — our system, not Android.

Three things follow from that. The device is enumerated by its own serial and in state **`device`**, not
`unauthorized` — this `adbd` is 2.3-era bionic and has no authentication to demand (the serial is the one already
listed in `docs/01-device.md`, so it identifies nothing new). The shell lands on **our** initramfs on the vendor
kernel, which is the whole point of the exercise: Android's `init` and `zygote` never ran (`docs/05-lucinaos.md`).
And `adb push` / `adb pull` round-tripped a 38-byte file with matching sha256.

That last one matters more than it looks. `lucina-sshd` has **no sftp and no scp subsystem**, so until this build
every file move in or out of the handset was `tar | ssh 'tar -x'`. The adb channel is the only way to copy a file
that does not depend on our own SSH server being able to carry it.

The limit, stated plainly: adb gets you **uid 2000**, SSH gets you uid 0. `adbd` sets its own uid down before it
touches the gadget nodes (§ 9.4), so this channel is a shell user's shell, and root stays on SSH.

## 9.3 Wi-Fi, now from inside the image

The bring-up in `scripts/startim1-wifi.sh` used to be the only way onto the WLAN. It is now in `/init`, with the
same result and the same constraints (`docs/08-wifi-and-panel.md`): the AR6003 enumerates on `mmc1` only after
`ar6000.ko` is insmod'ed, `/system` is mounted read-only to get the modules and the firmware, `dhcpcd` is still
broken so the address is static, power save is still switched off.

Measured on the live handset after the association came up from the boot logic:

* `wlan0` took its static address on the owner's LAN (deliberately not printed here; the mechanism and the
  `WIFI_IP=` variable are in `docs/08`),
* `ssh root@<wlan0>` returned **uid 0**,
* `ping` host → handset: **4 packets sent, 4 received, 0% loss, avg 2.303 ms** — the same order as the 2.3 ms in
  `docs/08`, now with the supplicant started by our own boot logic instead of by a script.

## 9.4 Four bugs, each one found by running it rather than reading it

The boot logic ran against the live handset and four defects showed up, none of which any amount of reading the
script would have caught. Each is listed with the measurement that exposed it.

### The `/proc/mtd` parser handed a size to `mknod`

`/proc/mtd` on this handset reads:

```
mtd11: 08000000 00020000 "system"
```

`08000000` is the **size**, `00020000` the erase size; the label is the number. The parser took the first field, so
`mount_system` tried to make a node with minor 134,217,728 and the kernel answered:

```
mknod: number 134217728 is not in 0..1048575 range
```

The second half of the same bug was the major: it came from the `mtd` line of `/proc/devices`, which is **90**, the
character side (`/dev/mtdN`, the ioctl interface). `mount` wants `mtdblock`, which is **31**. The correct node is
`b 31 11` — minor from the label, major from the `mtdblock` line — which is exactly what `scripts/startim1-wifi.sh`
had always done, and is why that script worked while `/init` could not mount `/system`.

### In ash, a bad token inside `$(( ))` is a fatal syntax error, not a failed substitution

This is the reason a Wi-Fi failure looked like **silence**. An unvalidated token in an arithmetic expansion does not
make one command fail and set a status; it is a syntax error for the shell that is *running*, so the detached block
exits on the spot — before it has logged a single line. A guard written as `if [ $(( $(some probe) - 1 )) -ge 0 ]`
on a probe that returned a non-number kills the whole branch invisibly. Fixed by validating the token before it
enters the expansion, so the block survives to report the bad value.

### The vendor `wpa_supplicant` segfaults on a config owned by root

`docs/08` lists three ways this build dies, all of them about the config's *contents*. There is a fourth, about the
config file's *ownership*, and it is the one that bites a root-started bring-up. Isolated by mode, on the handset:

| `/tmp/wpa.conf` | result |
|---|---|
| `0600`, root:root | **rc 139** — SIGSEGV |
| `0644`, root:root | runs |
| `0600`, owned by uid 1010 | runs, **associates within 20 s** |

The mechanism is visible in `ps`: the process sets uid down to **1010 (`wifi`)** and then opens the config file a
*second* time — by which point a root-owned 0600 file is unreadable to it. So the config must be `chown 1010`, and
kept 0600-class, because the alternative that also works (0644) puts the passphrase in a world-readable file on a
partition that is tmpfs but still readable by every uid that survives on this handset.

Related, and it burned the "already up, leave it alone" guard: `iwconfig` prints `ESSID:""` for an interface that has
**not** associated, and a test written as `grep 'ESSID:"'` matches that empty string as happily as a real one. The
guard has to be `ESSID:"[^"]`, or it declares success on the down case and never starts the supplicant.

**One thing this leaves open, published as open.** `scripts/startim1-wifi.sh` writes its config on the handset as
root and `chmod 600` — the combination that measured `rc 139` above — yet the association quoted in `docs/08` came
out of that script and worked. Both statements come from this handset. Nothing measured on 2026-12-05 evening
explains the pair, and no cause is claimed here, so the script is left exactly as published rather than quietly
"fixed". What is settled is the `/init` side only: it `chown 1010`s the config, and that is the path measured to
associate within 20 s.

### adbd drops privileges too, and a running adbd proves nothing

Same class of bug, different uid: `adbd` sets down to **2000 (`shell`)** *before* it opens `/dev/android_adb`. The
two adb nodes are misc devices whose minors `/init` reads out of `/proc/misc` and mknod'ed by hand; done as
root-owned `0660`, the daemon started, stayed up, and opened **zero** file descriptors, and `adb devices` was empty.
`chown 2000` on the two nodes fixed it — `adbd` then holds both gadget nodes.

Two rules came out of that, and they are the reason `/init` checks what it checks:

* **A running `adbd` proves nothing; an open `/dev/android_adb` fd proves the link.** The check is
  `ls -l /proc/<pid>/fd | grep -c android_adb`, not `kill -0` and not the exit status. (`adbd` is written so that a
  working one never exits, so its status carries no information anyway.)
* **Only one `adbd` may hold the gadget.** The live handset had **three** `adbd` processes, two of them with no fd
  at all — each a previous attempt that "started successfully" and was stealing nothing but its own memory.

## 9.5 Two host-side traps that look like phone bugs

Both read as the phone being broken. Neither is.

**Every composition change is a real USB disconnect.** Enabling `adb` re-binds the gadget (§ 9.2), so the host's
RNDIS interface is destroyed and created again: it comes back **admin-DOWN and without an address**, and udev
renames it on the way back — `usb0` becomes an `enx<MAC>`-style name built from a gadget MAC that is not stable
across boots (`docs/01-device.md`) — after which NetworkManager has no profile for it and ignores it. The cable
shell therefore looks dead after a composition change until the host says otherwise:

```sh
ip link set <if> up
ip addr add <host-ip>/24 dev <if>
```

**Only one adb server can own the device.** An unprivileged server on the default port 5037 — the one with a udev
ACL on `/dev/bus/usb/*` — sees the handset. A second server started as root on another port sees **nothing**: the
device node is held, and "no devices" is that fact's only symptom. It reads as an authorization or driver failure
and is neither.

## 9.6 The self-test that rebooted into our own image

`lucina-sshd`'s self-test in `/init` used to `reboot -f` after five failed ident probes, into Android — the comment
said it was for `/proc/last_kmsg` and adb. That was written when `boot` held Android, where a reboot really was an
escape hatch. `boot` holds **Diana** now, so by then it was a boot loop against our own image, and it loses the log
every time it fires. It now reports the failure to the log and stops there: nothing `/init` starts gets to reboot
the handset on its own again.

## 9.7 Getting into fastboot once Android is gone

Every recipe in this repo that reaches the boot loader — `AGENTS.md`'s `adb reboot bootloader && fastboot boot …`,
`docs/05-lucinaos.md` § *Boot image* — was taken while **Android** was what the handset booted, and went through
Android's init. With Android no longer started, none of the *deliberate* software routes exist:

* `/proc/sys/kernel/restart_cmd` **does not exist** in this kernel build,
* **zero** `kexec` hits in the kernel image (`firmware/Image.raw`),
* no `PCOM_RESET` path to the boot loader mode (the `PCOM_RESET_CHIP` the Phase-0 kernel uses is a warm reset to
  normal boot, `docs/07-usb-bring-up.md`).

What § 10 found instead is that the boot loader is reachable through a **failed boot**, not a working one:
`reboot -f` resets the handset (BusyBox's soft `reboot` does nothing at all here — no kernel message, uptime keeps
climbing), and when LK cannot read the partition it tries to boot, it **drops into fastboot by itself**
(`18d1:d00d`, `fastboot devices` → `MSM7627A fastboot`). No hand on the device was needed for that. Holding
**Power + Volume Down** still works and remains the way in from a *healthy* `boot`. (`fastboot getvar` is still
never issued at this handset — `docs/05-lucinaos.md`.)

## 9.8 The image all of this went into, and what is still unproven

`out/diana-startim1/lucina-diana.img`, sha256
`4b124075f5e76c9ccc22b4b82992a7f0b74e7b745afae5dc98476afc654a34b4`, **5,271,552 bytes of the 7,340,032 the
`recovery` partition holds** — 182,272 B more than the 5,089,280 B build of 18:18 that is actually on the flash (the
difference is page-2048 rounded, and `/sbin/adbd` alone accounts for 138,388 B of it).

Verified by unpacking the packed bytes of the built image, not by trusting the build log:

| path in the image | check |
|---|---|
| `/init` | sha256 `d6d6c811311b31ac…`, identical to the source file |
| `/sbin/adbd` | sha256 `15d99b757dbcf66f…` — the vendor binary, unmodified |
| `/etc/lucina/wifi.conf` | present, mode **0600** |

That last row carries a consequence worth saying out loud, because it supersedes a sentence in `docs/08` § *What is
deliberately not done here*: moving Wi-Fi into `/init` means the SSID and the passphrase now travel **inside the
initramfs**, so the built image contains them (that is why `0600` is checked on unpack, and why no image built with
credentials in it is a candidate for publishing). `docs/08`'s "the passphrase is not in the image" was true of the
script era and is **not** true of this build. Nothing on this page, and no file in this repo, carries a passphrase.

**Now proven: all of it running from `/init` as PID 1 on a cold boot** (§ 10 has the boot log). Every measurement in
§§ 9.1–9.5 was taken by running the same logic through a root shell that was already up — with `/system` already
mounted, a controlling terminal, and the gadget already bound — so the order the blocks run in, the adb re-bind
underneath a live SSH session, and the wait for association were all untested until the image was actually flashed
and reset. They work: the boot log reports the Wi-Fi association and `adbd` holding two fds on the gadget device,
with no prior setup of any kind, and SSH answers as root over the cable and over the air on the same boot.

| | status |
|---|---|
| `adb shell` on Diana, host needs no kernel driver | works, uid 2000, hostname `lucinaos`, 2.6.38.6+ |
| `adb push` / `pull` against Diana | works, 38-byte round trip, sha256 matches — our sshd has no sftp/scp |
| composition `283b:2055` (rndis + adb), three interfaces | works, observed on the host |
| SSH over Wi-Fi as root from `/init`'s own logic | works, uid 0, 4/4 pings, avg 2.303 ms |
| the four bugs (`mtdblock` major/minor, `$(( ))`, `chown 1010`, `chown 2000`) | fixed, each with its measurement above |
| the same logic cold-booted from `/init` as PID 1 | **works**, measured on the flashed build, § 10 |
| a software route into fastboot with Android gone | no *deliberate* one; an unreadable `boot` makes LK enter fastboot by itself (§ 10) |
| this image on the flash | **yes** — `boot` reads back byte-identical to `4b124075…`; `recovery` still holds the earlier `203e1ed7…` build on purpose |
