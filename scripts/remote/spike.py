#!/usr/bin/env python3
"""A job that needs MB megabytes for about 40 seconds: the memory shape of a build
or a big import. Touches every page, holds it, touches it all again three times,
then exits 0. If the kernel OOM-kills it, the exit status is 137."""
import sys
import time

mb = int(sys.argv[1])
page = 4096
t0 = time.monotonic()
buf = bytearray(mb * 1024 * 1024)
for i in range(0, len(buf), page):
    buf[i] = 1
print(f"allocated {mb} MB in {time.monotonic() - t0:.1f} s", flush=True)
for n in range(3):
    time.sleep(10)
    t = time.monotonic()
    for i in range(0, len(buf), page):
        buf[i] = (buf[i] + 1) & 0xFF
    print(f"pass {n + 1}: touched {mb} MB in {time.monotonic() - t:.1f} s", flush=True)
print(f"done in {time.monotonic() - t0:.1f} s", flush=True)
