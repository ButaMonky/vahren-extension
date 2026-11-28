# TASK-059：選択メニュー
- BATCH-09 の 5（最後）。試験 `tests/editor_select_menu.gd`。
- 2026-11-28 追記：ユーザーの答え（背景の地形＝「未設定」）のため、未設定の地形のデータと画像、使い方ガイドを足すことを許す。
```scope
allow: prototypes/09_strategy/scripts/editor/**
allow: prototypes/09_strategy/assets/editor_icons/**
allow: prototypes/09_strategy/tests/**
allow: prototypes/09_strategy/data/terrains.json
allow: prototypes/09_strategy/data/tileset.json
allow: prototypes/09_strategy/assets/**/unset.png
allow: prototypes/09_strategy/assets/**/unset.png.import
allow: docs/editor-guide.md
allow: docs/codex/reports/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```
## 決まり（GIMP の選択メニューの並び。作る＝動く、後＝「まだ」）
- 作る：すべて選択（Ctrl+A）・選択の解除（Shift+Ctrl+A）・選択範囲の反転（Ctrl+I）・色域の選択（TASK-058）・**境界をぼかす**（半径を打つ窓。Shift+Ctrl+F は GIMP の古いキー。今の GIMP には無いので付けなくてよい）・**境界の明確化**（0.5 以上を 1、未満を 0）・**選択範囲の縮小**（N マス）・**拡大**（N マス）・**縁取り選択**（縁の帯を N マス。ぼかし付き/なし）・**穴の削除**（選択に囲まれた小さな穴を埋める）・**角を丸める**（半径）・選択の表示の切り替え（Ctrl+T）。
- 後：選択範囲のフロート化・パスを選択範囲に・選択範囲エディター・選択範囲を歪める・クイックマスク（Shift+Q）・チャンネルに保存・選択範囲をパスに。
- どれも選択の記録に入る（元に戻せる）。
## 試験で確かめること
1. 作る項目の 1 つずつの結果（縮小・拡大で縁が N マス動く、縁取りで帯になる、穴の削除で穴が埋まる、明確化で 0/1 になる、角を丸めるで角のマスが外れる）。
2. 後の項目は押しても落ちず「まだ」と出る。
3. 全部元に戻せる。今の試験と照合値 7 本。
4. 最後に docs/editor-guide.md に BATCH-09 の機能（統合したメニュー、描画の高さ、キー操作、選択）を足す。
