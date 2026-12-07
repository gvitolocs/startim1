# 8. The LCD and the Wi-Fi (2026-12-05)

Two subsystems the handset has been refusing this whole time, both of them worked on 2026-12-05, with no write to
NAND and nothing that survives a reboot. The screen shows a picture; the shell is reachable over the air.

Everything below was read off the device through the USB RNDIS root shell that `boot`/`recovery` now gives
(`docs/05-lucinaos.md`), so it is Diana's own view of the hardware, not Android's.

## 8.1 The panel: what the framebuffer actually is

```
# cat /proc/fb
0 msmfb30_80301
# ls -l /dev/fb0
crw-rw-rw- 1 root root 29, 0 /dev/fb0
```

The vendor `msm_fb` driver brings up a real 16-bit framebuffer on this board and publishes its geometry in sysfs:

| sysfs attribute | value |
|---|---|
| `name` / `msm_fb_type` | `msmfb30_80301` / `unknown panel` |
| `modes` | `U:320x480p-0` |
| `bits_per_pixel` | `16` |
| `stride` | `640` |
| `virtual_size` | `320,1440` |
| `pan` / `rotate` / `state` | `0,0` / `0` / `0` |
| `dev` | `29:0` |

`stride` 640 = 320 px x 2 B, `virtual_size` 1440 = 480 x 3, so the buffer is **three pages of 307,200 bytes** and
the whole device is 921,600 bytes. Confirmed by writing a 921,600-byte file as `bs=307200 count=3` and reading all
three pages back: identical SHA-256 going in and coming out (`0e4f2da0ec4b4641533bb54acc30bbf783dd020c904ebcb82f861cc11593997b`).

`msm_fb_type=unknown panel` is honest — the driver never identifies the HX8357D — and the log shows what it does
instead, the fallback path:

```
mipi_dsi_panel_power ili9487 reset
mipi_hx8357_dsi_init
```

**Pixel format: RGB565, two bytes little-endian per pixel, R in bits 11-15, G in 5-10, B in 0-4.** This is not an
assumption; it was proved by reading the framebuffer back and decoding it into legible text with those exact bit
ranges, and it matches the writer's own packing (one character cell is drawn as `packed as u8` at offset 0 and
`packed >> 8` at offset 1, low byte first).

Only 5 bits of red and blue and 6 of green survive, so a photograph on this glass has 32 usable neutral levels.
The splash that is on the screen now was therefore dithered down to those 32 grays (Floyd-Steinberg, median-cut)
before encoding, and letterboxed: the portrait is 1072x1448, so fitting 3:4 into a 2:3 panel leaves black bars
rather than losing the subject's head.

### The trap: the panel powers off when the last fd closes

This is the reason a correct image can still produce a black screen. `msm_fb` runs `lcd_off` when the **last**
opener of `/dev/fb0` closes it:

```
[ 2359.526659] mipi_hx8357_lcd_on start     <- something opened /dev/fb0
[ 2359.676707] mipi_hx8357_lcd_on end
[ 2359.706677] mipi_hx8357_lcd_off start    <- it closed again
[ 2359.866652] mipi_hx8357_lcd_off end
[ 2424.356727] mipi_dsi_panel_power ili9487 reset
[ 2424.636655] mipi_hx8357_lcd_on start     <- the keeper opened it
[ 2424.786715] mipi_hx8357_lcd_on end       <- and no lcd_off since
```

The pixels stay in memory — a read-back is still byte-exact — but the glass is dark, and nothing in sysfs tells
you: `blank` reads **empty** and `state` reads `0` either way, and
`/sys/class/leds/lcd-backlight/brightness` stays at `255` of `255`. **That sentence used to end "the backlight is not
what went off; the panel is", and as a rule about this device it was wrong.** It is right about *this* blackout — the
panel's controller really is what dropped, and `brightness` really did not change — but the lamp is a separate thing
that this path does not switch either: the same `mipi_hx8357_lcd_off` runs on a sysfs `blank`, and measuring the pin
across one shows the lamp still fed (`out hi`) while the glass is dark. So "unchanged `brightness`" was never
evidence about the lamp; the file that reports the lamp is `/sys/kernel/debug/gpio`, which lists
**`gpio-96 (lcdc_bl_en)`** with its level (`docs/16-the-standby-light-that-stayed-on.md` §§ 16.1, 16.3, 16.6).

So any tool that writes the screen and exits can blank the handset. To keep an image visible, hold the device
open for as long as it should be seen:

```sh
setsid sh -c 'exec > /dev/fb0 2>/dev/null < /dev/null; while :; do sleep 3600; done' &
```

That is the whole workaround, and it is what is on the device now (a detached `sh` with fd 1 on `/dev/fb0`,
reparented to PID 1, its child `sleep` inheriting the descriptor). `echo 0 > /sys/class/graphics/fb0/blank`
afterwards costs nothing and does no harm.

`lucina-fbtext` — the boot-log writer in the initramfs — is why the screen has anything on it during a normal
boot: it opens `/dev/fb0` once and stays open, so it never trips `lcd_off`. It redraws **all three pages** on
every change, which is why the pages are identical; a pan to a page nobody painted would show a stale frame.

### The text renderer's font, from source

`crates/lucina-fbtext/src/main.rs` draws with the `font8x16` table: 8 px wide, 16 px tall, one byte per scanline,
**MSB is the leftmost pixel** (`bits & (0x80 >> bit)`). At 320x480 that is a 40 x 30 character grid; scrolling is a
`copy_within` of one text band (`16 * pitch` bytes) per page plus a cleared band at the bottom. Non-ASCII input is
clamped into the table's range instead of dropped. Nothing here is device-specific, which is why the same binary
works on QEMU's different panel and on this one.

## 8.2 Wi-Fi: the radio is an AR6003 on SDIO, and it works

`ssh root@<wlan-address>` now returns uid 0 over the air. The radio is a **Qualcomm Atheros AR6003** on MMC host
`mmc1`, and it is not built into the kernel — the vendor ships it as two modules, which is why nothing appears at
boot and why loading them by hand is the entire bring-up:

```
CONFIG_WLAN=y
CONFIG_LIBRA_SDIOIF=m
# CONFIG_ATH6K_LEGACY is not set
```

| piece | where | what it is |
|---|---|---|
| SDIO glue | `/system/lib/modules/librasdioif.ko` | "WLAN SDIODriver" — vregs `wlan2`/`wlan3`/`wlan4`/`wlan_tcx0`, `chip_power_qrf6285`, WLAN reset GPIO |
| driver | `/system/wifi/ar6000.ko` | "Driver to access the AR600x Device, version 3.1.1.776", Qualcomm Atheros, params `fwpath`/`ifname`/`testmode` |
| firmware | `/system/wifi/ath6k/AR6003/hw2.1.1/athwlan.bin` | (`hw2.0` is also present) |
| alias | `sdio:c*v0271d0301*` | vendor 0x0271, device 0x0301 = AR6003 |

Both modules carry vermagic `2.6.38.6+ preempt mod_unload ARMv7` — the same string the running kernel reports, so
they load with no version fight. **The card does not exist until the driver asks for it**: `mmc1` sits at
"No card detect facilities available" from boot, and the SDIO enumeration happens as a side effect of the
`insmod`:

```sh
/system/bin/insmod /system/lib/modules/librasdioif.ko
/system/bin/insmod /system/wifi/ar6000.ko ifname=wlan0 fwpath=/system/wifi/ath6k/
```

```
[ 2722.952708] mmc1: new high speed SDIO card at address 0001
[ 2723.015279] MAC from EEPROM 00:03:7F:05:C0:CA
[ 2723.067294] ath6k/AR6003/hw2.1.1/athwlan.bin firmware will be loaded
[ 2723.581988] Completed loading the module ar6000_avail_ev
```

`/system` is mounted read-only for this (`mknod /dev/block/mtdblock11 b 31 11`, `mount -t yaffs2 -o ro`), so no
NAND write is involved; the same goes for `/data` (`mtdblock12`).

The vendor userspace under `/system/bin` is bionic and **runs as-is under Diana** — `insmod`, `iwconfig`,
`iwlist`, `wpa_supplicant`, `dhcpcd` all start without a shim. Diana's own BusyBox has no `insmod`, no `iwconfig`
and no `udhcpc`, so this is the one place where reading Android's partition is genuinely useful.

### Three ways this `wpa_supplicant` dies, and the config that survives

The build is `wpa_supplicant v0.8.x` from an embWiSe/QCT fork. Its own stock config (`/system/etc/wifi/wpa_supplicant.conf`)
carries a `ctrl_interface=DIR=/data/system/wpa_supplicant GROUP=wifi` line that cannot be used as-is here:

1. `-B` and `-f <logfile>` **segfault**. Run it detached with `setsid` and a shell redirect instead.
2. `ctrl_interface=DIR=<path>` with **no** `GROUP=` segfaults during config parse, before printing anything.
3. `ctrl_interface=DIR=<path> GROUP=<grp>` gets further, then exits on `chown[ctrl_interface]: Operation not
   permitted`: the process has already setuid'd to uid 1010 (`wifi`) — visible in `ps` — and uid 1010 cannot chown
   the directory it just made.

A config with **no `ctrl_interface` line at all** works, and the price of it is no `wpa_cli`:

```
network={
  ssid="<your SSID>"
  psk="<your passphrase>"
  key_mgmt=WPA-PSK
}
```

```sh
setsid sh -c '/system/bin/wpa_supplicant -i wlan0 -c /tmp/wpa.conf -D wext -dd > /tmp/wpa.log 2>&1' &
```

Association, as the driver reports it:

```
wlan0  AR6000 802.11ng  ESSID:"<your SSID>"
       Mode:Managed  Frequency:2.462 GHz  Access Point: 60:B5:8D:B2:51:B5  Bit Rate:52 Mb/s  Tx-Power:14 dBm
       Link Quality:39/94  Signal level:-56 dBm  Noise level:-96 dBm
```

`iwconfig` also prints `Encryption key:00  Security mode:open` while the WPA2 keys are in fact installed and
passing traffic — that line is the driver's report, not the state.

### The MAC address is a trap

The driver reads the burned-in address, prints it, and then **throws it away**:

```
MAC from EEPROM 00:03:7F:05:C0:CA
android_readwrite_file: file /data/misc/wifi/softmac filp_open error
Warning! Random MAC address is just for testing purpose
MAC from random generated 02:03:7F:F3:55:C6
```

What `wlan0` uses is the random one — `02:` is the locally-administered bit. On a read-only `/data`, `softmac`
cannot be read or written, so **the WLAN MAC changes every boot**: no DHCP reservation and no hostname-based trust
will hold. And it cannot be pinned from user space either, which the driver says plainly:

```
# ifconfig wlan0 down; ifconfig wlan0 hw ether 00:03:7F:05:C0:CA
ifconfig: SIOCSIFHWADDR: Not supported
```

The only route to a stable address is to make `/data/misc/wifi/softmac` exist, which is a write to `/data` and
therefore the owner's decision. What the test did prove is that `ifconfig wlan0 down; ifconfig wlan0 up` costs
nothing: the supplicant re-associates on its own and traffic keeps flowing, so the bring-up can be re-run while a
session is live on the other interface.

### DHCP does not work here, so the address is static

`/system/bin/dhcpcd -d -L wlan0` and `-d -n wlan0` exit immediately, print nothing, take no lease — even after
bind-mounting a tmpfs over `/data/misc/dhcp` to give it somewhere writable. `/system/etc/dhcpcd/` ships only
`dhcpcd-hooks` and `dhcpcd-run-hooks`, no `dhcpcd.conf`. Rather than reverse a 4.0.15 client, the bring-up sets a
static address in the LAN the host is already on and adds a default route. That is enough for SSH.

### Power management costs fifty times the latency

Out of the box `Power Management:on`, and the link is bad: **21-249 ms (avg 132 ms)** host to handset, avg 56 ms
handset to gateway. After switching it off:

```sh
/system/bin/iwconfig wlan0 power off
```

```
# host -> handset, 6 packets
rtt min/avg/max/mdev = 1.335/2.307/4.293/1.179 ms   0% packet loss
# handset -> gateway, 4 packets
round-trip min/avg/max = 1.424/2.868/4.442 ms       0% packet loss
```

Two milliseconds is indistinguishable from the cable in feel. Worth knowing: this driver accepts the standard
`iwconfig` power call but supports **none** of the `iwpriv` commands its own strings advertise
(`iwpriv wlan0 get_mac_addr` -> `wlan0: no private ioctls`), so read the driver's status from `dmesg` and
`iwconfig`, not from `iwpriv`.

### Trusting the host key on a new interface

The WLAN address is new to `ssh`, so the naive move is `StrictHostKeyChecking=no` — which is exactly the mistake
`AGENTS.md` warns about. Instead: the same `sshd` answers on both interfaces, so `ssh-keyscan -t ed25519` is run
against the cable address (already trusted) and the WLAN address, the key material compared, and only a match is
appended to `known_hosts`. The script in `scripts/` does this and refuses to connect on a mismatch.

## 8.3 Reproduce it

```sh
SSID="<your SSID>" PSK="<your passphrase>" WIFI_IP=<a free address on your network> WIFI_GW=<that gateway> ./scripts/startim1-wifi.sh
```

`scripts/startim1-wifi.sh` mounts `/system` read-only, loads the two modules in the right order, writes the
supplicant config to `/tmp` on the handset, waits for the association, sets power management off, gives the
address, checks reachability from both ends and prints the SSH command. It is idempotent and **entirely RAM-only**:
it writes nothing to NAND, and none of it survives a reboot. Run it again after each boot.

**What is deliberately not done here.** None of this is in Diana's `/init`, so the handset does not join a network
by itself and the screen does not show a splash on boot. Making either behaviour automatic means rebuilding the
initramfs and writing `boot` or `recovery` again — which is the owner's call, not ours, and is the only reason this
is a script and not a default. The passphrase is not in this repo, not in the image and not printed by the script;
on the owner's workstation it comes out of their own secret broker instead of the command line.

| | status |
|---|---|
| `/dev/fb0` at 320x480 RGB565, 3 pages | works, verified by read-back hashing |
| arbitrary picture on the LCD | works, needs a held fd to stay visible |
| boot log on the LCD (`lucina-fbtext`) | works, started by `/init` |
| AR6003 association + WPA2 | works, RAM-only, needs re-running after a reboot |
| SSH over Wi-Fi as root | works, ~2 ms RTT with power save off |
| a stable Wi-Fi MAC | no — randomised at every boot, and `SIOCSIFHWADDR` is refused; only a writable `/data` fixes it |
| DHCP on the handset | broken (dhcpcd exits without output) — static address instead |
| `wpa_cli` against the supplicant | unavailable — `ctrl_interface` cannot be used by this build |
| WiFi or splash surviving a reboot | no — needs a rebuilt initramfs and a write to `boot`, owner's decision |
