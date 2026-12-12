# ISSUE-1524 PSDを編集可能な帯へ展開する

担当 Codex。起点 7baf34f4、枝 codex/1524-editable-psd-drop。関連 #1160・#1522。既存の演出へのドロップ、画像帯、入れ子の編集画面を使う。

- PSD・PSBのRGB 8ビットレイヤーを位置、名前、奥行き順、初期表示状態とグループを保って展開する。生成RGBA画像は既存の作品配布で同梱する。元のPSDを書き換えない。
- 同じ場面にある通常合成の画像帯同士は、土台のIDを使うクリッピングを描画する。両方の位置やキーを個別に編集でき、土台にアルファを一回適用する。対応しないPSDの調整・合成・グループ効果を無言で別の絵にしない。
- 実PSDで取り込み、保存と移設、Undo/Redo、通常章で参照の維持を確認。半透明・移動・前後関係の描画を照合する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_psd_import.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_psd_import.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/shaders/cutscene_clip_group.gdshader
allow: prototypes/09_strategy/shaders/cutscene_clip_group.gdshader.uid
allow: prototypes/09_strategy/tests/editor_cutscene_psd_drop.gd
allow: prototypes/09_strategy/tests/editor_cutscene_psd_drop.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1524-editable-psd-drop.md
```