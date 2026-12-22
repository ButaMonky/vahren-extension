# #2673 段階5b 報告：頭書きの値を Lua へ渡して保存する

- 仕様書：docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md（5b、3章。9章の10点は作者の決定ですべて A）
- 変更：`cutscene_script_control.gd`、`cutscene_sample.gd`（`_filter_item`）、`cutscene_effect_context.gd`
- 新規：試験 `tests/cutscene_script_s5_values.gd`

## できたこと
- 効果の項目に `script_values` を持たせ、`"@"`（選んでいる区切り）と `"@名前": {…}`（区切りごとの値）で保存する
- 再生時は保存した値を、頭書きの型と範囲を確かめてから Lua に渡す。型違い・範囲外・壊れた値は既定値に戻す。入れ物そのものは Lua に渡さない
- 帯に付けた効果・効果帯の複製とエイリアスでも値が写る
- 右クリックの「初期値にする」で値も覚え、追加と「設定を初期化」で入れ直す（覚えた値が無ければ消す）

## 保存形式
- 足すだけ（版の番号は変えない）。`script_values` が無い作品は今までと同じに動く

## 注意（この段階だけの状態）
- 値を入れる右パネルの欄はまだ無い（5c・5d）。書き込みの上限（64 KiB・256 鍵）は欄と一緒に 5c で入れる
- 読む側の上限は無い（手で作った巨大な値で下見が重くなり得る。5c で書き込み上限と合わせて検討）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s5_values（新規）：成功 50 失敗 0（JSON 往復の前後、区切りの切り替え、初期値と取り消し）
- s5_header 82/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、unified_band_effects 50/0、layer_effect_bands 39/0、段階2〜4 の試験：失敗 0
- 保存・読込：length_ctrl_save 5/0、number_formula_save 50/0、window_roundtrip 876/0
- 画面：effect_alias 41/0、effect_bands 4223/0、attached_effects 224/0、inspector_cache 28/0
- editor_issue_1645_effect_context は 38/2（右クリックメニューの寸法）。変更前の版でも同じ失敗
- Windows の作業 PC では未実施（CI の Windows 照合値で代える）
- 独立レビュー：承認（止めない指摘2件は上の「注意」に記載）
