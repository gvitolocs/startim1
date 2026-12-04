#!/usr/bin/env python3
"""Android 2.3 whole-file OTA signature: 256-byte raw RSA (no DigestInfo) in the zip comment."""
import hashlib, struct, subprocess, sys
from cryptography.hazmat.primitives import serialization

inp, cert, key, out = sys.argv[1:5]
data = open(inp, 'rb').read()
assert data[-2:] == b'\x00\x00', "input zip must have an empty comment"
assert data[-22:-18] == b'PK\x05\x06'
signed_len = len(data) - 2
sha = hashlib.sha1(data[:signed_len]).digest()
em = b'\x00\x01' + b'\xff' * (256 - 3 - 20) + b'\x00' + sha

priv = serialization.load_pem_private_key(open(key, 'rb').read(), password=None)
nums = priv.private_numbers()
n, d = nums.public_numbers.n, nums.d
sig = pow(int.from_bytes(em, 'big'), d, n).to_bytes(256, 'big')
assert pow(int.from_bytes(sig, 'big'), priv.private_numbers().public_numbers.e, n) == int.from_bytes(em, 'big'), "self-check failed"

comment = sig + struct.pack('<H', 262) + b'\xff\xff' + struct.pack('<H', 262)
open(out, 'wb').write(data[:signed_len] + struct.pack('<H', 262) + comment)
print(f"signed_len={signed_len} total={len(data[:signed_len]) + 264}")

d2 = open(out, 'rb').read()
c = struct.unpack('<H', d2[-2:])[0]
eocd_size = c + 22
e = d2[-eocd_size:]
assert e[:4] == b'PK\x05\x06'
assert e[eocd_size - 4:eocd_size - 2] == b'\xff\xff', "footer ff ff"
sig_field = e[eocd_size - 6 - 256:eocd_size - 6]
sl = len(d2) - eocd_size + 22 - 2
h = hashlib.sha1(d2[:sl]).digest()
em2 = b'\x00\x01' + b'\xff' * (256 - 3 - 20) + b'\x00' + h
ok = pow(int.from_bytes(sig_field, 'big'), priv.private_numbers().public_numbers.e, n) == int.from_bytes(em2, 'big')
print("recovery-style verify:", "OK" if ok else "FAIL")
