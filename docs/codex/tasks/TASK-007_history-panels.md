# TASK-007：エディターの「元に戻す」を1つの部品にまとめ、パネルの入れ物を作る

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` に `6675eba`（PR #8 の取り込み）があることを確かめる。無ければ始めずにユーザーに伝える）
- 作業ブランチ：`codex/TASK-007-history-panels`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-007.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：
  - `prototypes/09_strategy/tests/check_history.gd`（`history.gd` だけを調べる。画面なし）
  - `prototypes/09_strategy/tests/editor_history.gd`（エディターに組み込んだ形を調べる。画面あり）

最初に `AGENTS.md` と `CLAUDE.md` を読み、`AGENTS.md` 3 章の「始め方」どおりに始めてください。

---

## 0. 何のための作業か
今の「元に戻す・やり直し」は、`editor_main.gd` の中の配列 `_undo`・`_redo` と関数 `_undo_redo()` に直接書かれています。
これから「地形の種類」「効果」「物の定義」などのパネル（データを編集する画面）をたくさん足します。
パネルも同じ「元に戻す」を使えるように、**記録の仕組みを `history.gd` という1つの部品に切り出し**、
パネルを足すときの決まった形（`editor_panel.gd`）と、パネルを並べる入れ物（「データ」の窓）を作ります。

**エディターの見た目と動き（塗る・置く・元に戻す・保存）は、今と同じに保つ**のが一番大事です。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/history.gd
allow: prototypes/09_strategy/scripts/editor/editor_panel.gd
allow: prototypes/09_strategy/scripts/editor/panel_terrain_list.gd
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/tool_gimmick.gd
allow: prototypes/09_strategy/tests/editor_check.gd
allow: prototypes/09_strategy/tests/editor_objects.gd
allow: prototypes/09_strategy/tests/editor_gimmick.gd
allow: prototypes/09_strategy/tests/editor_marks.gd
allow: prototypes/09_strategy/tests/editor_codex_01.gd
allow: prototypes/09_strategy/tests/editor_authoring.gd
allow: prototypes/09_strategy/tests/editor_fort.gd
allow: prototypes/09_strategy/tests/check_terrain_library.gd
deny: prototypes/09_strategy/tests/check_history.gd
deny: prototypes/09_strategy/tests/editor_history.gd
```

- `.uid` ファイル（Godot が自動で作る `xxx.gd.uid`）は**コミットしない**（`git status` に出ても足さない）。
- 既存の試験（上の8本）は、**5 章の「決まった置き換え」だけ**をしてよい。それ以外の行は1文字も変えない。

## 2. 作るもの・変えるもの（全体）
| ファイル | 新規／変更 | 何をするか |
|---|---|---|
| `scripts/editor/history.gd` | 新規 | 記録の部品（3 章） |
| `scripts/editor/editor_panel.gd` | 新規 | パネルのひな形（4-1） |
| `scripts/editor/panel_terrain_list.gd` | 新規 | 見本のパネル「地形の一覧」（4-2） |
| `scripts/editor/editor_main.gd` | 変更 | `_undo`・`_redo`・`_undo_redo` をやめて `history` を使う。「データ」の窓（4-3） |
| `scripts/editor/tool_gimmick.gd` | 変更 | 2か所だけ（5-2） |
| 既存の試験8本 | 変更 | 決まった置き換えだけ（5-3） |

## 3. `scripts/editor/history.gd`（記録の部品）
`extends RefCounted`。ファイルの頭に日本語で役目を書く。次の形で作る（試験 `check_history.gd` がこの名前で呼ぶ）。

| 名前 | 形 | 何をするか |
|---|---|---|
| `signal changed` | 合図 | 記録が変わったとき（下の表）に1回出す |
| `max_steps` | `var max_steps := 200` | 元に戻せる記録の最大数 |
| `push(label: String, undo_func: Callable, redo_func: Callable) -> void` | | 「もう済んだ変更」を1件記録する。**関数は呼ばない**。やり直しの記録は全部消す。`max_steps` を超えたら古い方から捨てる。`changed` を出す |
| `undo() -> bool` | | いちばん新しい記録の `undo_func` を呼び、その記録をやり直し側へ移す。記録が無ければ何もせず `false` |
| `redo() -> bool` | | やり直し側のいちばん新しい記録の `redo_func` を呼び、元に戻す側へ移す。無ければ `false` |
| `clear() -> void` | | 両方の記録を消す。**空でも** `changed` を出す |
| `truncate(count: int) -> void` | | 元に戻す側の記録を `count` 件まで減らし（新しい方を捨てる）、やり直し側を消す。**関数は呼ばない**。何も変わらないとき（元に戻す側が `count` 件以下で、やり直し側が空）は何もせず、合図も出さない |
| `undo_count() -> int` / `redo_count() -> int` | | それぞれの件数 |
| `undo_label() -> String` / `redo_label() -> String` | | それぞれのいちばん新しい記録の名前。無ければ `""` |

決まり：
- 1件の記録は辞書 `{"label": String, "undo": Callable, "redo": Callable}` で持つ（中の持ち方は自由だが、外から配列を直接さわらせない）。
- **`undo_func` / `redo_func` を呼んでいる最中に `push()` が呼ばれたら、無視する**（`undo()` の中で `replace_map()` などが動いても、記録が二重にならないように）。`var _busy := false` を使い、呼ぶ前に `true`、呼んだ後に `false` にする。`_busy` の間は `undo()`・`redo()` も `false` を返して何もしない。
- `changed` を出すのは：`push`・`undo`（成功時）・`redo`（成功時）・`clear`（いつも）・`truncate`（変わったとき）。

## 4. パネルの形と「データ」の窓

### 4-1. `scripts/editor/editor_panel.gd`（パネルのひな形）
道具のひな形 `editor_tool.gd` と同じ考え方。`extends RefCounted`。

```gdscript
# マップエディターの「パネル」（データを編集する画面）のひな形。
# パネルを増やすときは、これを extends したファイルを1つ作り、editor_main.gd の PANELS に足すだけでよい。
# 値を変えたら editor.push_custom(名前, 元に戻す関数, やり直す関数) で記録する（元に戻せるようにするため）。
extends RefCounted

var editor                      # editor_main.gd
var title := ""                 # タブに出す名前


# 「データ」の窓を開いたときに、box の中に部品を作る
func build(_box: VBoxContainer) -> void:
	pass
```

### 4-2. `scripts/editor/panel_terrain_list.gd`（見本のパネル。見るだけ）
- `extends "res://scripts/editor/editor_panel.gd"`
- `_init()` で `title = "地形の一覧"`
- `build(box)`：`editor.terrain_ids()` の順に、1行ずつ `Label` を足す。文字は `"%s　%s" % [id, 地形の名前]`（名前は `editor.data["terrains"][id]` の `"name"`。無ければ空文字）。
- 編集はしない（次の TASK-008 で、編集できる「地形の種類」パネルをこの形で作る）。

### 4-3. `editor_main.gd` の「データ」の窓
- 定数 `const PANELS := [preload("res://scripts/editor/panel_terrain_list.gd")]` を `PANEL_W` の下に置く。
- 変数 `var data_window: AcceptDialog` を足す。
- 関数 `open_data_window() -> void`：
  1. `data_window` があって `is_instance_valid(data_window)` なら、`data_window.popup_centered()` だけして終わる（**2回押しても窓は1つ**）。
  2. 無ければ `AcceptDialog` を作り、`title = "データ"`。
  3. `TabContainer` を作り、**`name = "Tabs"`**、`custom_minimum_size = Vector2(720, 480)`。窓の子にする。
  4. `PANELS` の順に `P.new()` でパネルを作り、`panel.editor = self`。`VBoxContainer` を作り、`name = panel.title`（タブの名前になる）にして `Tabs` の子にし、`panel.build(その VBoxContainer)` を呼ぶ。
  5. 窓を `_ui.add_child()` して `popup_centered()`。
- 上の帯の「やり直し」ボタンのすぐ右に「データ」ボタンを足し、押すと `open_data_window()`。

## 5. `editor_main.gd` の「元に戻す」を `history` に置き換える

### 5-1. `editor_main.gd`（今のコードの場所と、置き換え後の形）
1. 変数：`var _undo: Array = []` と `var _redo: Array = []` を消し、次を足す：
   ```gdscript
   var history := preload("history.gd").new()   # 元に戻す・やり直しの記録
   var undo_button: Button
   var redo_button: Button
   ```
2. `_ready()`：`files.setup(self)` の次の行に `history.max_steps = UNDO_MAX` と `history.changed.connect(_update_history_buttons)` を足す。
3. `_open_dict()`：`_undo.clear()` と `_redo.clear()` の2行を `history.clear()` の1行にする（`dirty = false` はそのまま、その後ろ）。
4. `replace_map()`：`record` が真のときの4行（`_undo.append(...)`〜`_redo.clear()`）を次の1行にする：
   `_push_record({"snapshot_before": map.to_dict().duplicate(true), "snapshot_after": d.duplicate(true)}, "地図の入れ替え")`
5. `end_edit()`：`_undo.append(rec)`〜`_redo.clear()` の4行を `_push_record(rec, tools[tool_i].title)` の1行にする。
6. `end_meta_edit()`：`_undo.append({...})` と `_redo.clear()` の2行を、同じ辞書で `_push_record({...}, "地点などの変更")` の1行にする。
7. `_undo_redo(from, to, use_before)` を消し、代わりに次を作る：
   - `func _apply_record(rec: Dictionary, use_before: bool) -> void`：今の `_undo_redo` の中身から、①最初の `if _painting or from.is_empty(): return` ②`var rec: Dictionary = from.pop_back()` ③`to.append(rec)`（2か所）を取り除いたもの。`snapshot_before` の場合は `replace_map(..., false)` して `return`。残り（マス・物・地点など・`dirty = true`・`_update_title()`・`_flush()`）は今と同じ。
   - 次の関数（このまま書いてよい）：
   ```gdscript
   # 元に戻す（塗っている途中は何もしない）
   func undo() -> void:
   	if not _painting:
   		history.undo()


   # やり直す（塗っている途中は何もしない）
   func redo() -> void:
   	if not _painting:
   		history.redo()


   # パネルなどが自分で変えた値を記録する（変更はもう済んでいる前提）
   func push_custom(label: String, undo_func: Callable, redo_func: Callable) -> void:
   	history.push(label, undo_func, redo_func)
   	dirty = true
   	_update_title()


   # 地図の編集の記録（end_edit などで作る辞書）を history に入れる
   func _push_record(rec: Dictionary, label: String) -> void:
   	history.push(label, _apply_record.bind(rec, true), _apply_record.bind(rec, false))


   # 元に戻す・やり直しのボタンを、押せるかどうかと説明に合わせる
   func _update_history_buttons() -> void:
   	if undo_button == null:
   		return
   	undo_button.disabled = history.undo_count() == 0
   	redo_button.disabled = history.redo_count() == 0
   	undo_button.tooltip_text = ("元に戻す：" + history.undo_label()) if history.undo_count() > 0 else "元に戻す"
   	redo_button.tooltip_text = ("やり直し：" + history.redo_label()) if history.redo_count() > 0 else "やり直し"
   ```
8. キー：`_unhandled_input()` の `KEY_Z` / `KEY_Y` の3か所の `_undo_redo(...)` を、元に戻す方は `undo()`、やり直す方は `redo()` にする（Ctrl+Shift+Z と Ctrl+Y がやり直し）。
9. 上の帯のボタン：今の「元に戻す」「やり直し」の2行を次にする：
   ```gdscript
   undo_button = _button("元に戻す", undo)
   redo_button = _button("やり直し", redo)
   bar.add_child(undo_button)
   bar.add_child(redo_button)
   bar.add_child(_button("データ", open_data_window))
   _update_history_buttons()
   ```
10. 置き換えの後、`editor_main.gd` の中に `_undo`・`_redo`・`_undo_redo` という名前が**1つも残っていない**こと（`Select-String` で確かめ、結果を報告書に貼る）。

### 5-2. `tool_gimmick.gd`（2か所だけ）
- `_record_undo = editor._undo.size()` → `_record_undo = editor.history.undo_count()`
- `editor._undo.resize(_record_undo)` と次の行の `editor._redo.clear()` の2行 → `editor.history.truncate(_record_undo)` の1行

### 5-3. 既存の試験8本の「決まった置き換え」（これ以外は変えない）
| 今の書き方 | 置き換え後 |
|---|---|
| `ed._undo_redo(ed._undo, ed._redo, true)`（空白の有無は問わない） | `ed.undo()` |
| `ed._undo_redo(ed._redo, ed._undo, false)`（空白の有無は問わない） | `ed.redo()` |
| `ed._undo.size()` | `ed.history.undo_count()` |

対象：`editor_check.gd`・`editor_objects.gd`・`editor_gimmick.gd`・`editor_marks.gd`・`editor_codex_01.gd`・`editor_authoring.gd`・`editor_fort.gd`・`check_terrain_library.gd`。
置き換えの後、`tests/` の中に `_undo_redo`・`ed._undo`・`ed._redo` が残っていないこと（`Select-String` の結果を報告書に貼る）。

## 6. 確認の手順（全部やって、出力をそのまま報告書に貼る）
`<console.exe>` は `AGENTS.md` 3 章の Godot のコンソール版。`prototypes/09_strategy` を `--path` に渡す。

1. 型の確認：`history.gd`・`editor_panel.gd`・`panel_terrain_list.gd`・`editor_main.gd`・`tool_gimmick.gd` をそれぞれ `--check-only` で確かめる。
2. `--headless` で `res://tests/check_history.gd` → 最後に `履歴の試験：成功 22、失敗 0`、終了コード 0。
3. 画面ありで `res://tests/editor_history.gd` → 最後に `履歴（エディター）の試験：成功 34、失敗 0`、終了コード 0。
4. 画面ありで、置き換えた既存の試験8本を1回ずつ動かし、それぞれの最後の数行を貼る。どれも、今までと同じ結果（「同じ：はい」「失敗 0」「NG 0」など）になること。
5. 手で確かめる（報告書に結果を書く）：`マップエディター.bat` を起動し、①高さを塗る→「元に戻す」ボタンにマウスを乗せると「元に戻す：高さ」と出る→押すと戻る→「やり直し」で戻る、②Ctrl+Z / Ctrl+Y でも同じ、③「データ」ボタンで窓が開き「地形の一覧」のタブに地形が並ぶ、④その画面の画像を `docs/codex/reports/images/TASK-007/` に保存。
6. 範囲の検査：`python tools/check_scope.py --spec docs/codex/tasks/TASK-007_history-panels.md --base origin/prototypes-02-09` → NG 0 件。
7. `git status` がきれい（`.uid` ファイルは足さずに残っていてよいが、報告書にその一覧を書く）。

## 7. やってはいけないこと
- 合格の試験2本（`check_history.gd`・`editor_history.gd`）を変える。
- 既存の試験を、5-3 の置き換え以外で変える（期待する値を変える、行を消す、など）。
- エディターのほかの動き（塗り方・置き方・保存の形・道具の順番・キー）を変える。ついでの整理や名前の変更をする。
- Godot の `UndoRedo` クラスを使う（途中から先の記録を捨てる `truncate` ができないため、自前の `history.gd` にする）。
- 「データ」の窓に、見本以外のパネル（編集できるパネル）を足す。

## 8. 終わったときの状態（チェックリスト）
- [ ] 6 章の 1〜7 が全部できた
- [ ] 報告書：6 章の出力、5-1 の 10 と 5-3 の確かめの結果、画像の場所、迷った所と判断
- [ ] `AGENTS.md` 3 章の「終わり方」どおりに push して、プルリクエストを出した（取り込みはしない）
