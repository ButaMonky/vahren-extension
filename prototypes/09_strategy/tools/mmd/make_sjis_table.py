# Shift_JIS（cp932）の2バイト文字 → Unicode の表を作る。PMD の名前は Shift_JIS で書かれているが、Godot には読む仕組みが無いため。
# 出力：data/mmd/sjis_table.bin（リトル・エンディアンの 16bit、先頭バイト 60 種 × 2 バイト目 256 種。0 は文字なし）。
# 使い方：python3 tools/mmd/make_sjis_table.py
import struct, pathlib
leads = list(range(0x81, 0xA0)) + list(range(0xE0, 0xFD))
out = bytearray()
for lead in leads:
    for trail in range(256):
        code = 0
        try:
            ch = bytes([lead, trail]).decode("cp932")
            if len(ch) == 1:
                code = ord(ch)
        except UnicodeDecodeError:
            pass
        out += struct.pack("<H", code if code < 0x10000 else 0)
path = pathlib.Path(__file__).resolve().parents[2] / "data" / "mmd" / "sjis_table.bin"
path.write_bytes(out)
print(path, len(out))
