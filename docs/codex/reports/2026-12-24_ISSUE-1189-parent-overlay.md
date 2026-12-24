# #1189 子の編集中に親を薄く重ねる（2026-12-24）

## 変更
- 新規 `cutscene_parent_overlay.gd`（切り替え・親の選択・案内・時刻の計算・絵の重ね）
- `cutscene_preview_row.gd`（部品を足す）、`cutscene_preview_stage.gd`（重ねる場所）
- `cutscene_editor.gd`（`edit_shot`、`_render_time`、`_changed`、画面組み立ての重ねる1行）
- 試験 `check_cutscene_parent_overlay.gd`、`editor_cutscene_parent_overlay.gd`
- 作品には何も保存しない。

## 試験（成功/失敗）
- 新規：計算 7/0、画面 19/0
- 既存：1640_preview_row 40/0、1645_open_child 74/0、compositions(画面) 32/0、composition_loop 15/0、
  composition_refs 11/0、compositions(計算) 23/0、object_placement_preview 15/0、1178 12/0、
  1646_preview_lens 476/0、1210_preview_speed 12/0、1642_preview_zoom 51/0、1205_transparency 終了コード0（件数表示の行は未抽出）
- `tools/run_tests.ps1` は未実施。
- 画面の画像：`2026-12-24_ISSUE-1189-parent-overlay.png`

## 仕様との違い・限界
- 2段以上の親：直前の親だけを重ねる（祖父母は重ねない。理由の表示はしない）。
- 「この帯では重ねられません」を出すのは、時間制御が帯の時間に重なる場合、クリック待ちの間も進むくり返し帯、
  参照が解けない場合、親の時刻で子の帯を取り出せない場合（非表示・画像合成に含まれる等）。帯の速度の項目は現状ない。
- 親の画面全体に掛かる効果は、手前の絵と奥の絵に分かれて掛かるため、本番の見た目と少し違う場合がある。
- 親が無い場面では、操作の列に理由の文が常に出る。
- 大きさ0は帯の拡大率の下限が0.05のため、グループ制御の拡大率0で確認した。
