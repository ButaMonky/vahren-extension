# 報告：つなぎ役 battle_native.cpp を役割ごとのファイルに分ける（#2023 段階4）

## したこと
- `prototypes/09_strategy/native/godot/battle_native.cpp`（2405行）の関数を**中身を変えずに**6ファイルへ移した：
  battle_native.cpp（呼べる関数の一覧・準備・1刻み・命令・照合値・途中保存）／battle_native_terrain.cpp（地図・地形）／
  battle_native_types.cpp（兵種のデータと規則）／battle_native_skills.cpp（効果・対象選び・召喚）／
  battle_native_classic.cpp（原作式の技）／battle_native_read.cpp（表示のための読み出し）。
- 各ファイルの頭に役割と足し方を書いた。地図の文書 `docs/battle-code-map.md` に「2.5 つなぎ役」の表を足した。
- 小さな static の部品（read_vt_rules・effect_pulse_delta・dict_ints・target_spec_from・sec_to_ticks・classic_part_from）は、使う関数と同じファイルへ移したので共通の置き場は要らなかった。

## 確かめたこと
- 元のファイルの空行以外の行は、見出し2行（「---- 効果 ----」「---- 追加した動き方 ----」）を除いて全部どこかへ移っている（機械的に照合）。
- 照合値：`hash=cb28a9fe94cc8b20`（同じ）。同じ種で同じ結果：はい。
- Godot の戦闘まわりの試験152本の出力を前の段階（PR2024）と比べ、違いは一時ファイル名・辞書の表示順だけ。
- Linux .so・Windows .dll を組み直した（SConstruct は godot/*.cpp を拾うので変えていない）。
