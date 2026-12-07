#!/bin/sh
# Bring a starTIM1's Wi-Fi up and report the SSH address it answers on.  docs/08-wifi-and-panel.md.
#
# RAM-only: /system and /data are mounted read-only, the two vendor Wi-Fi modules come out of the handset's own
# /system/wifi and the supplicant config is written to /tmp. Nothing is written to NAND and nothing survives a
# reboot, which is the point -- run this after a boot and the handset is back on the WLAN.
#
#   SSID  network name                     (required)
#   PSK   WPA passphrase                   (required, or use PSK_FILE to keep it out of the process list)
#   DEV_USB  (read off the handset)        the USB RNDIS address, which is how this script reaches the handset; set
#                                          it only when adb cannot be used to find it
#   ADB / ADB_SERIAL  (adb)                the command used to read that address, for a host with several devices
#   WIFI_IP / WIFI_GW                     (required) the static address and gateway for wlan0, on your own network
#   WIFI_NET  255.255.255.0               the netmask that goes with them
#
# No addresses live in this file. The cable address belongs to the handset, so the script asks the handset for it
# over adb -- the one channel that exists before an address does (docs/09-adb-and-the-two-channels.md § 9.1) -- and
# the WLAN address belongs to you, so you have to say what it is.
#
# Why static: this build's /system/bin/dhcpcd 4.0.15 exits immediately without taking a lease, even with a
# writable /data/misc/dhcp (docs/08-wifi-and-panel.md, "DHCP does not work here").
set -eu

DEV_USB=${DEV_USB:-}
ADB=${ADB:-adb}
ADB_SERIAL=${ADB_SERIAL:-}
SSID=${SSID:-}
PSK=${PSK:-}
PSK_FILE=${PSK_FILE:-}
WIFI_IP=${WIFI_IP:-}
WIFI_NET=${WIFI_NET:-255.255.255.0}
WIFI_GW=${WIFI_GW:-}
SSH='ssh -o BatchMode=yes -o ConnectTimeout=8'
CONF=${CONF:-/tmp/startim1-wpa.$$.conf}

say() { printf '%s %s\n' "$(date -u +%H:%M:%S)" "$*"; }
die() { say "$*"; exit 1; }

if [ -n "$PSK_FILE" ]; then
    [ -s "$PSK_FILE" ] || die "PSK_FILE=$PSK_FILE is empty"
    PSK=$(head -n 1 "$PSK_FILE")
fi
[ -n "$SSID" ] && [ -n "$PSK" ] || die "set SSID and PSK (or PSK_FILE): SSID=... PSK=... $0"
[ -n "$WIFI_IP" ] && [ -n "$WIFI_GW" ] || die "set WIFI_IP and WIFI_GW for the network you are joining: this repo carries no addresses"

# The cable address is the handset's own, so ask the handset for it. `ifconfig` is what this build provably has and
# the vendor adb shell runs as uid 2000, which may read an interface but not change one; adb over a pty writes CRLF.
rndis_ip_from_device() {
    if [ -n "$ADB_SERIAL" ]; then
        "$ADB" -s "$ADB_SERIAL" shell ifconfig usb0 2> /dev/null
    else
        "$ADB" shell ifconfig usb0 2> /dev/null
    fi | tr -d '\r' | sed -nE 's/.*inet (addr:)?([0-9.]+).*/\2/p' | head -n 1
}

if [ -z "$DEV_USB" ]; then
    DEV_USB=$(rndis_ip_from_device)
    [ -n "$DEV_USB" ] || die "no DEV_USB, and adb reported no usb0 address: check the cable and 'adb devices', or set DEV_USB from 'ifconfig usb0' on the handset"
    say "cable address read off the handset: $DEV_USB"
fi
umask 077
trap 'rm -f "$CONF"' EXIT INT TERM

# 1. the supplicant config, minus the lines this vendor build cannot parse: `ctrl_interface=DIR=` with no GROUP=
# segfaults, and a plain ctrl_interface makes the supplicant chown after it has setuid'd to uid 1010, which fails.
printf 'network={\n  ssid="%s"\n  psk="%s"\n  key_mgmt=WPA-PSK\n}\n' "$SSID" "$PSK" > "$CONF"
unset PSK

$SSH -o StrictHostKeyChecking=accept-new root@"$DEV_USB" true 2> /dev/null \
    || die "no shell on $DEV_USB -- the handset is not running Diana over the cable"
say "handset answers on $DEV_USB"

# 2. the passphrase only ever reaches the handset over the already-trusted cable, into tmpfs
$SSH root@"$DEV_USB" 'cat > /tmp/wpa.conf && chmod 600 /tmp/wpa.conf' < "$CONF"

# 3. radio, driver, supplicant -- each step is skipped when it is already done
$SSH root@"$DEV_USB" 'sh -s' <<'REMOTE'
set -e
mkdir -p /dev/block /system
[ -e /dev/block/mtdblock11 ] || mknod /dev/block/mtdblock11 b 31 11
grep -q " /system " /proc/mounts || mount -t yaffs2 -o ro /dev/block/mtdblock11 /system
grep -q '^librasdioif ' /proc/modules || /system/bin/insmod /system/lib/modules/librasdioif.ko
# mmc1 does not enumerate the combo until the driver asks for it: the SDIO scan is a side effect of this insmod
grep -q '^ar6000 ' /proc/modules || /system/bin/insmod /system/wifi/ar6000.ko ifname=wlan0 fwpath=/system/wifi/ath6k/

# The driver discards the burned-in address when /data/misc/wifi/softmac is unreadable and uses a random one, so
# the WLAN MAC changes every boot. It cannot be pinned from user space here:
#   ifconfig wlan0 down; ifconfig wlan0 hw ether <eeprom> -> SIOCSIFHWADDR: Not supported
# So read it out and report it; a stable address would need softmac to exist on a writable /data (a NAND write).
hw=$(dmesg | sed -n 's/.*MAC from EEPROM \([0-9A-Fa-f:]*\).*/\1/p' | tail -1)
[ -n "$hw" ] && echo "burned-in MAC $hw -- wlan0 comes up randomised, so expect a new address each boot"
ifconfig wlan0 up

if ! ps 2> /dev/null | grep -q '[w]pa_supplicant'; then
    # -B and -f segfault on this build, so detach by hand and redirect
    setsid sh -c '/system/bin/wpa_supplicant -i wlan0 -c /tmp/wpa.conf -D wext -dd > /tmp/wpa.log 2>&1' &
fi
i=0
while [ $i -lt 30 ]; do
    /system/bin/iwconfig wlan0 2> /dev/null | grep -q 'Access Point: *[0-9A-Fa-f]' && break
    i=$((i + 1)); sleep 1
done

# power save costs ~50x the round trip on this driver: 132 ms average with it on, 2.3 ms with it off
/system/bin/iwconfig wlan0 power off > /dev/null 2>&1 || true
/system/bin/iwconfig wlan0 2> /dev/null | sed -n '1,3p'
REMOTE

# 4. address, then prove the link. The gateway probe only means something if the gateway is on the subnet we were
# given, so a mismatch is reported instead of quietly printing "Network unreachable".
$SSH root@"$DEV_USB" "ifconfig wlan0 $WIFI_IP netmask $WIFI_NET up; route add default gw $WIFI_GW wlan0 2> /dev/null || true"
case "$WIFI_GW" in
    "${WIFI_IP%.*}."*) $SSH root@"$DEV_USB" "ping -c 3 -W 3 $WIFI_GW 2>&1 | tail -2" ;;
    *) say "skipping the gateway probe: $WIFI_GW is not on $WIFI_IP/$WIFI_NET (a /24 is assumed) -- set WIFI_GW" ;;
esac

# 5. the Wi-Fi address must present the host key we already trust from the cable, or we do not connect
usbkey=$(ssh-keyscan -T 15 -t ed25519 "$DEV_USB" 2> /dev/null | grep -v '^#' | awk '{print $2, $3}' | sort -u)
wifikey=$(ssh-keyscan -T 15 -t ed25519 "$WIFI_IP" 2> /dev/null | grep -v '^#' | awk '{print $2, $3}' | sort -u)
[ -n "$wifikey" ] || die "nothing answering on $WIFI_IP:9 -- the association or the address did not take"
[ "$usbkey" = "$wifikey" ] || die "host key on $WIFI_IP does not match $DEV_USB -- refusing to connect"
ssh-keyscan -T 15 -t ed25519 "$WIFI_IP" 2> /dev/null | grep -v '^#' >> "$HOME/.ssh/known_hosts"
say "same host key on both links; connecting over the WLAN"
$SSH root@"$WIFI_IP" 'id -u; ifconfig wlan0 | sed -n 2p'
say "ssh root@$WIFI_IP"
