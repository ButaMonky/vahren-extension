# #2673 段階5e 報告：obj.setanchor の値

- 仕様書：docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md（5e、3.6。9章の10点は作者の決定ですべて A）
- 変更：`cutscene_script_control.gd`
- 新規：試験 `tests/cutscene_script_s5_anchor.gd`

## できたこと
- `obj.setanchor` を仕様 3.6 のとおりに動かす（以前は何もしない関数だった）。変数に点の座標の表を入れ、点の数を返す
- 値の優先順は「保存した値 → 変数の値 → 引数の座標 → 自動の位置（上から時計回り）」
- `"a,b"`・`"a,b,c"`・`"track"`（つまみを点にする形）、表を直接渡す形、各オプション（line・loop・xyz・mesh・color・rgba・offset など）
- 上限：1回 64 点、1つの文で 16 回・256 点。`<?…?>` の中では何もしない
- 下見に出す点の記録を `pose["script_anchors"]` に足す（`band`・`order`・`block` 付き）。描くのとドラッグは 5f
- 保存した値の数の並びは、文に `setanchor` がある時だけ Lua に渡す。保存形式は不変

## 仕様に書かれていない所の決定
- 記録の形：`color` は Color か null（`rgba` は 0xAARRGGBB）、`points` は数を平らに並べた配列、`mesh` は `[]` か `[横,縦]`、`offset` は `[x,y,z]`
- 自動の位置は小数2桁
- 何もせず 0 を返す場合：`obj`・`math` など道具の名前、変数名に使えない名前、256 字を超える名前（`"a,b"` の形も）、`"a,b"` に無いつまみ、`"track"` でつまみが足りない時
- 16 回の上限は記録した呼び出しを数える（同じ名前の上書きも1回）。上限超えの知らせは物ごとに1回の警告
- 整数にできない色の値（1e300 など）は範囲に丸め、誤りにしない

## 気づいたこと
- `setanchor("pos", 100)` のように 64 点を超えると、変数には 64 点分しか入らない（仕様の「超えた分は作らない」どおり）。文が 100 点まで読むと誤りになる

## 試験（Godot 4.7.2、Linux xvfb。leaked・SCRIPT ERROR なし）
- s5_anchor（新規）45/0
- s5_panel_more 162/0、s5_panel 123/0、s5_header 83/0、s5_values 50/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、s2〜s4 の試験：失敗 0、window_roundtrip 876/0
- 既存の失敗（変更前と同数）：editor_issue_1645_effect_context 38/2、editor_issue_1650_preview_solid_contrast 427/32
- 独立レビュー：承認。小さい指摘（長い名前・整数にできない色）は直して試験を追加
