# 03 — Root diary: every route, in order, with evidence

Goal: a root-capable read path, to dump 18 MTD partitions before any write.

## 1. zergRush (CVE-2011-3874) — FAILED (patched)

The repo's prebuilt `zergRush-arm` is gone (404); it was rebuilt from `revolutionary/zergRush/zergRush.c` with
NDK r27 (`armv7a-linux-androideabi21`, `-no-pie`, `-std=gnu89`) plus a compat header providing
`socket_local_client()` and a `property_set()` that speaks init's property service
(`/dev/socket/property_service`, `struct prop_msg{cmd=1,name[32],value[92]}`), because 2.3.6's libc has no
`__system_property_set`.

Run output:
```
[+] Found a GingerBread ! 0x00000118
[*] Scooting ...
[*] Sending 149 zerglings ...
[*] Sending 189 zerglings ...
[-] Hellions with BLUE flames !
```
vold kept the same pid across the run → the use-after-free is fixed in this vendor libsysutils (18,088 B).
**Do not retry.**

## 2. KingRoot leftovers — UNUSABLE

`/system/xbin/ku.sud` and `/system/xbin/sutemp` are setuid root (2019/2022 mtimes), `/system/xbin/su -> ku.sud`.
Every mode (`su -c`, `su 0 cmd`, `ku.sud 0 cmd`, `su -i`) prints `[-] connect ui: Timer expired`: the binaries
create `.socketXXXXXX` inside `/data/data/com.kingroot.kinguser/cache` and broadcast
`com.kingroot.kinguser.SU_REQUEST`, waiting for ALLOW/S_DENY. The app is not installed (no `com.kingroot.*`
package), the data dir is 0700 and unreachable. No APK on the SD card.

## 3. /proc/pid/mem (CVE-2012-0056) — DISABLED

Writes through `/proc/<pid>/mem` return **EINVAL** for every target, including `/proc/self/mem` at the address
of a global. (Early EINVALs were also our own bug: bionic's `off_t` is 32-bit, so addresses above 0x7fffffff
need `lseek64`/`-D_FILE_OFFSET_BITS=64`; and `pwrite64` does not exist in 2.3.6 libc.) Once fixed, the write
path is still EINVAL everywhere: this kernel has mem_write disabled outright.

## 4. Recovery update.zip — REJECTED (twice, two formats)

First probe used the modern signapk PKCS#7 comment layout. That was wrong for a 2.3 recovery: its
`verify_file()` reads a **256-byte raw RSA signature** immediately before the last 6 bytes
`(sig_start, 0xff, 0xff, comment_size)` and verifies `0x00 0x01 ff..ff 0x00 || SHA1(signed_len)` by hand
(mincrypt, no DigestInfo).

`tools/sign23.py` builds exactly that (AOSP testkey, e=3; `signed_len = file_size - 2`; comment = 262 bytes).
The result self-verifies with the same arithmetic the recovery uses, and `/proc/sys/kernel/modprobe`-style
readback is not applicable — but the recovery still answered "signature verification failed" both times.
**The recovery does not trust the AOSP public test key; the door is shut.**

## 5. CVE-2012-4220 through /dev/diag — **WORKS**

`/dev/diag` is `crw-rw-rw-`. The diag driver's `DIAG_IOCTL_GET_DELAYED_RSP_ID` (ioctl 8) takes

```c
struct diagpkt_delay_params { void *rsp_ptr; int size; int *num_bytes_ptr; };
```

and writes the current 16-bit `delayed_rsp_id` to `*(u16*)rsp_ptr` — **with no access_ok()**, then sets
`*num_bytes_ptr = 2` and increments the id. Probe on the device:

```
ioctl1 ret=0 val=0x0001 nb=2
ioctl2 ret=0 val=0x0002 nb=2
ioctl3 ret=0 val=0x0003 nb=2
```

So it is a 2-byte arbitrary kernel write of a **monotonically increasing** value. Two consequences learned the
hard way:
* the id **saturates at 0xffff** and stops incrementing; only a reboot resets it;
* therefore, write all needed halfwords **in ascending value order**, one boot per run (`tools/diagexp2.c`
  does this).

Target: **`modprobe_path`** at `0xc0745ca4` (symbol `D modprobe_path` in `kernel/kallsyms.txt`). Writing
`/data/local/tmp/r` there and then `execve()`-ing a file whose first bytes are `ff ff ff ff` makes the kernel
call `request_module("binfmt-ffff")` → `call_usermodehelper(modprobe_path)` as **root**.

Verified output:
```
modprobe_path now: '/data/local/tmp/r'
=== proof:
uid=0(root) gid=0(root)
Linux version 2.6.38.6+ (buildsrv@lxdex2) (gcc version 4.4.3 (GCC) ) #1 PREEMPT Sat Jun 8 14:57:28 CST 2013
```

The primitive is per-boot: `modprobe_path` is kernel data, restored by reboot. `tools/restorem.c` can restore
it, but only in a boot where the id is still low enough (it needs values below the current id → wrap → the
0xffff trap). Simplest: reboot.

## Not tried / not needed

kgsl (world-writable `/dev/kgsl-3d0`) and perf_event LPEs were left alone once the diag primitive worked.
EDL/Sahara never enumerated; `fastboot oem edl` is unknown to this ABL; the `283b:2053` endpoint is a
kernel diag gadget that answers every framed command with a canned 5-byte body (no read path).
