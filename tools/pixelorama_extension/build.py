# 拡張機能を Pixelorama が読める zip にまとめる：dist/VahrenExport.zip
#   中身の場所は src/Extensions/VahrenExport/…（Pixelorama がこの場所から読む）
#   使い方：python3 tools/pixelorama_extension/build.py
import os, zipfile
here = os.path.dirname(os.path.abspath(__file__))
src = os.path.join(here, "VahrenExport")
dist = os.path.join(here, "dist")
os.makedirs(dist, exist_ok=True)
out = os.path.join(dist, "VahrenExport.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for name in sorted(os.listdir(src)):
        if name.endswith((".gd", ".tscn", ".json")):
            z.write(os.path.join(src, name), "src/Extensions/VahrenExport/" + name)
print(out)
