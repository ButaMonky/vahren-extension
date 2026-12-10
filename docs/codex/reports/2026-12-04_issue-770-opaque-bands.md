# 報告書：#770 地図が帯や欄の後ろに透けないようにする

- 担当：Claude
- 起点：PR #763 の枝 claude/map-menu-all-modes（0d66274）。#763 と同じ activate を触るので、その上に作った。
- 枝：claude/opaque-bands

## したこと
- `height_workbench.gd`：地図のタブの帯の背景（_tab_back）を、高さ・地形・物だけでなく全モードで出す。
- `editor_main.gd`：上の帯・モードのタブの帯・道具の帯・左右の欄・下の窓（タイムラインなど）・下の状態の帯の塗りを、少し透けていた濃さ（0.94〜0.97）から不透明にした。

## 試験
- `tests/editor_opaque_bands.gd`（新規、xvfb-run で動かす）：地形・高さ・物・区域・ギミック・素材の6モードで、地図を出した画面と隠した画面を撮り、上の帯・左右の欄・下の窓の画素が同じか比べる。変更前は成功0・失敗20、変更後は成功20・失敗0。
- `editor_menu_all_modes` 34/0、`editor_menu_merge` 175/0、`editor_slim_panels` 88/0。
