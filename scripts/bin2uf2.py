#!/usr/bin/env python3
"""bin2uf2 —— 把 .bin 转成 RP2350 能拖进去的 .uf2（不依赖 picotool）"""
import struct, sys, os

MAGIC0, MAGIC1, MAGIC_END = 0x0A324655, 0x9E5D5157, 0x0AB16F30
FLAG_FAMILY = 0x00002000
FAMILY_RP2350_ARM_S = 0xE48BFF59
BASE = 0x10000000

def main(src, dst, family=FAMILY_RP2350_ARM_S):
    data = open(src, 'rb').read()
    n = (len(data) + 255) // 256
    out = bytearray()
    for i in range(n):
        chunk = data[i*256:(i+1)*256]
        chunk = chunk + b'\xff' * (256 - len(chunk))
        hdr = struct.pack('<IIIIIIII', MAGIC0, MAGIC1, FLAG_FAMILY,
                          BASE + i*256, 256, i, n, family)
        out += hdr + chunk + b'\x00' * 220 + struct.pack('<I', MAGIC_END)
    open(dst, 'wb').write(out)
    print(f"OK  {os.path.basename(dst)}  {len(data)} bytes -> {len(out)} bytes  ({n} blocks)")

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("用法: bin2uf2.py 输入.bin 输出.uf2 [family_id十六进制]")
        sys.exit(1)
    fam = int(sys.argv[3], 16) if len(sys.argv) > 3 else FAMILY_RP2350_ARM_S
    main(sys.argv[1], sys.argv[2], fam)
