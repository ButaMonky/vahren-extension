# TASK-036：エディターの画面を「モード」で切り替える形にする（D-04）

- まとめ：**BATCH-04 の 1 番目**（`BATCH-04.md` を先に読むこと。見本の差分はなく、実装も試験も Codex が書く）
- 作業ブランチ：`codex/TASK-036-modes`（元：`prototypes-02-09`）
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-036.md`
- Codex が書く試験：`prototypes/09_strategy/tests/editor_modes.gd`（最後に「モードの試験：成功 N、失敗 0」と出し、失敗が 0 なら終了コード 0）
- C++ は変えません。

## 0. 目的
今は道具 13 個と全部の設定が左の列に縦に並んでいる（設定は全部で 369 項目）。作業ごとの**モード**に分け、そのモードに要らない道具・設定・窓は**出さない**。ユーザーと決めた画面の区画：

```
┌──────────────────────────────────────────────┐
│ 上の帯（今のまま：新規・開く・保存…・表示・試験戦闘）   │
├──────────────────────────────────────────────┤
│ モードのタブ：地形｜高さ｜物｜区域・配置｜ギミック｜素材 │ ← ModeTabs
├──────────────────────────────────────────────┤
│ よく使う設定の帯（ブラシの大きさ＋道具ごとの設定）       │ ← QuickBar
├──────┬──────────────────────────┬─────────┤
│道具の列│        地図                        │詳しい設定│
│ToolStrip│                                  │Inspector │
├──────┴──────────────────────────┴─────────┤
│ 下の窓（モードで中身が変わる。無いモードでは出さない）    │ ← BottomDock
├──────────────────────────────────────────────┤
│ 下の帯（今のまま：状態と使い方）                       │
└──────────────────────────────────────────────┘
```

## 1. さわってよいファイル
```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/editor_modes.gd
allow: prototypes/09_strategy/scripts/editor/editor_modes.gd.uid
allow: prototypes/09_strategy/scripts/editor/editor_tool.gd
allow: prototypes/09_strategy/scripts/editor/tool_height.gd
allow: prototypes/09_strategy/scripts/editor/tool_terrain.gd
allow: prototypes/09_strategy/scripts/editor/tool_gimmick.gd
allow: prototypes/09_strategy/tests/editor_modes.gd
allow: prototypes/09_strategy/tests/editor_modes.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/library/**
```
（今ある `tests/` のファイルは変えない。上の allow に無い道具のファイルも変えない。）

## 2. モードの定義（`scripts/editor/editor_modes.gd`、新規）
`extends RefCounted`。次の定数を持つ。道具は**スクリプトのパス**で書く。

```gdscript
const MODES := [
	{"id": "terrain", "name": "地形", "key": KEY_1, "tools": ["tool_terrain", "tool_edge", "tool_mask", "tool_select"], "bottom": ""},
	{"id": "height", "name": "高さ", "key": KEY_2, "tools": ["tool_height", "tool_mask", "tool_select"], "bottom": "section"},
	{"id": "object", "name": "物", "key": KEY_3, "tools": ["tool_object", "tool_fort", "tool_select"], "bottom": ""},
	{"id": "region", "name": "区域・配置", "key": KEY_4, "tools": ["tool_point", "tool_area", "tool_zone", "tool_deploy", "tool_select"], "bottom": ""},
	{"id": "gimmick", "name": "ギミック", "key": KEY_5, "tools": ["tool_gimmick"], "bottom": "timeline"},
	{"id": "assets", "name": "素材", "key": KEY_6, "tools": ["tool_assets"], "bottom": ""},
]
```
- `"tools"` の名前は `res://scripts/editor/<名前>.gd`。
- `static func mode_of_tool(script_name: String) -> String`：その道具を**最初に**含むモードの id（無ければ ""）。
- `static func index_of(id: String) -> int`：MODES の中の番号（無ければ -1）。

## 3. エディターの変更（`editor_main.gd`）
### 3-1. 持つもの
- `var mode := "terrain"`（今のモードの id）
- `var _last_tool := {}`（モード id → そのモードで最後に選んだ道具の番号）
- 画面の部品（試験で `find_child` できるよう、**この名前を付ける**）：`ModeTabs`（TabBar）・`QuickBar`（HBoxContainer）・`ToolStrip`（VBoxContainer。道具のボタンを縦に並べる）・`Inspector`（PanelContainer。中に ScrollContainer → VBoxContainer）・`BottomDock`（PanelContainer）
- `ed.tools` の中身と並び、`_select_tool(i)` の使い方は**今のまま**（今の試験が番号で道具を選んでいるため）。

### 3-2. `set_mode(id: String) -> void`
1. 知らない id なら何もしない。
2. `mode = id`、`ModeTabs` の選択をそのタブに合わせる。
3. `ToolStrip` には、そのモードの道具のボタンだけを出す（他は `visible = false`。ボタンは作り直さず、表示だけ切り替える）。
4. 道具を選ぶ：`_last_tool` にそのモードの番号があればそれ、無ければそのモードの最初の道具。`_select_tool` で選ぶ。
5. 下の窓：そのモードの `"bottom"` が `""` なら `BottomDock` を隠す。`"timeline"` ならギミックの道具の下の欄（今 `set_bottom_panel` で出しているもの）を `BottomDock` の中に出す。`"section"` なら、TASK-038 までは「断面の窓（TASK-038 で作ります）」と書いた Label だけを出す。

### 3-3. `_select_tool(i)` の変更
- 選んだ道具が今のモードに無ければ、`EditorModes.mode_of_tool` のモードへ先に切り替える（`set_mode` を呼び、その後でその道具を選ぶ。`_last_tool` も更新）。
- 道具のキー（T・H・E …）を押したときも同じ（今のモードに無い道具なら、その道具のモードに切り替わる）。
- 数字キー 1〜6 でモードを切り替える（文字入力の欄にフォーカスがあるときは切り替えない）。

### 3-4. 設定の置き場所
- **ブラシの大きさ**の横棒は左の列から `QuickBar` のいちばん左へ移す。`tools[tool_i].uses_brush()` が false の道具では隠す。
- 道具の設定は、今までの `build_options(box)` の中身を `Inspector` の中に出す（左の列にはもう出さない）。
- `editor_tool.gd` に次の 2 つを足す（どちらも、何もしない既定の中身でよい。今の道具はそのまま動く）：
  - `func build_quick(bar: HBoxContainer) -> void`：よく使う設定を `QuickBar` に出す。
  - `func sections() -> Array`：`Inspector` に出す区画の一覧 `[[区画の名前, Callable(box: VBoxContainer)], …]`。既定は `[["設定", build_options]]`。
- `Inspector` は区画ごとに `FoldableContainer`（Godot 4.7 の折りたためる部品。`title` に区画の名前）を作り、その中の VBoxContainer を Callable に渡す。折りたたんだ状態は、道具とモードを行き来しても覚えておく（区画の名前ごとに `editor._folded` 辞書に保存）。
- **高さの道具**（`tool_height.gd`）を最初の手本として分ける：
  - `build_quick`：効き方（OptionButton）・強さ（横棒）・高さの刻み（SpinBox）。今 `build_options` で作っているものと同じ値・同じ動き。
  - `sections`：`[["形", 形の選択], ["やり方", やり方のボタン], ["数値", そのやり方の数値（量・そろえる高さ・終わりの高さ・段の数）], ["説明", 説明の文]]`。同じ設定を QuickBar と Inspector の両方に出さない。
- **地形を塗る道具**（`tool_terrain.gd`）：`sections` を `[["形", …], ["地形", 地形の一覧], ["説明", …]]` に分ける（中身は今のまま）。
- ほかの道具は `sections` を作らない（既定の 1 区画で出る）。
- **ギミックの道具**（`tool_gimmick.gd`）：下の欄（タイムライン）を、自分で `_ui` に置かず `BottomDock` に出すようにする（`set_bottom_panel` を `BottomDock` を使う形に直してよい）。ギミックのモード以外では出さない。

### 3-5. 画面の大きさ
1920×1080 を基準に：ToolStrip の幅 150、Inspector の幅 380、ModeTabs の高さ 36、QuickBar の高さ 44、BottomDock の高さ 300（出すときだけ）。地図はその残り。ミニマップは今の位置のまま（Inspector と重なるなら Inspector の左へずらす）。

## 4. 試験で確かめること（`tests/editor_modes.gd` に全部入れる）
1. `EditorModes.MODES` の id が順に `terrain, height, object, region, gimmick, assets`。名前が `地形, 高さ, 物, 区域・配置, ギミック, 素材`。
2. `mode_of_tool("tool_height") == "height"`、`mode_of_tool("tool_mask") == "terrain"`（最初に含むモード）、`mode_of_tool("tool_select") == "terrain"`、`mode_of_tool("none") == ""`。`index_of("gimmick") == 4`、`index_of("x") == -1`。
3. エディターを開いた直後：`ed.mode == "terrain"`、選んでいる道具は「地形を塗る」。
4. `ModeTabs`・`QuickBar`・`ToolStrip`・`Inspector`・`BottomDock` が `find_child` で見つかる。`ModeTabs` のタブの数が 6、タブの名前が 1 と同じ。
5. 各モードで `set_mode` したとき、`ToolStrip` の見えているボタンの文字が、そのモードの道具の名前と同じ順で同じ数（6 モード全部）。
6. `set_mode("height")` → 選んでいる道具が「高さ」。高さで「守り」を選んで `set_mode("terrain")` → `set_mode("height")` に戻すと「守り」が選ばれている（`_last_tool`）。
7. 地形のモードで `_select_tool(高さの番号)` → `ed.mode == "height"` に自動で切り替わる。`_select_tool(素材の番号)` → `"assets"`。
8. `BottomDock`：地形・物・区域・配置・素材のモードでは見えない。ギミックでは見えて、中にタイムライン（`TimelineView`）がある。高さでは見えて、中に「断面の窓」を含む Label がある。ギミックから地形に戻すと見えなくなり、タイムラインも見えない。
9. ブラシの横棒が `QuickBar` の中にある。「地形を塗る」「高さ」「守り」では見え、「地点」「素材」では見えない。
10. 高さの道具を選ぶと：`QuickBar` に効き方・強さ・刻みの部品がある。`Inspector` に「形」「やり方」「数値」「説明」の 4 つの `FoldableContainer` がこの順にある。`Inspector` に効き方の OptionButton は無い（重ねて出さない）。
11. `QuickBar` の強さの横棒を 0.5 にすると `tool.strength == 0.5`。刻みを 6 にすると `tool.snap_step == 6`。効き方を「なめらか」にすると `tool.falloff == "smooth"`。
12. 「やり方」の区画を折りたたむ → 地形のモードへ行って高さに戻る → 「やり方」は折りたたまれたまま。
13. 地形を塗る道具：`Inspector` に「形」「地形」「説明」の区画がある。区画を作らない道具（例：地点）は「設定」の 1 区画。
14. 数字キー：`2` を押す入力（`InputEventKey`）を送ると `ed.mode == "height"`、`5` で `"gimmick"`。文字入力の欄（LineEdit）にフォーカスがあるときは変わらない。
15. 道具のキー：地形のモードで `H` を押す入力を送ると、モードが高さになり、道具が「高さ」になる。
16. モードを全部切り替えても、地図（`ed.map`）と元に戻すの記録の数は変わらない。
17. 画面を 1920×1080 で作り、全部のモードを順に表示しても落ちない。試験の最後に ERROR・leaked が出ない。

## 5. 確認の手順（出力をそのまま報告書に貼る）
1. `res://tests/editor_modes.gd`（画面あり）→ 失敗 0。
2. `BATCH-04.md` の 3 章の今までの試験を全部（画面あり・画面なし）。照合値 7 本が変わらないこと。
3. 6 つのモードそれぞれの画面写真（1920×1080）を `docs/codex/reports/TASK-036/` に置いて報告書に貼る。
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-036_modes.md --base origin/prototypes-02-09` → NG 0 件。
5. `git status` がきれい。

## 6. やってはいけないこと
- 今ある `tests/` のファイルを変える。道具の動き（何をどう変えるか）を変える。`ed.tools` の並びを変える。
- 仕様書に無い設定や道具を足す。
