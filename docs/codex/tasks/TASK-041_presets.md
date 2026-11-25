# TASK-041：形の保存（プリセット）

- **BATCH-05 の 3 番目（最後）**。元：`codex/TASK-040-shape-tool`。報告書 `docs/codex/reports/YYYY-MM-DD_TASK-041.md`
- Codex が書く試験：`tests/editor_shape_presets.gd`（最後に「形の保存の試験：成功 N、失敗 0」）

```scope
allow: prototypes/09_strategy/scripts/editor/shape_presets.gd
allow: prototypes/09_strategy/scripts/editor/shape_presets.gd.uid
allow: prototypes/09_strategy/scripts/editor/tool_shape.gd
allow: prototypes/09_strategy/data/editor/shape_presets.json
allow: prototypes/09_strategy/tests/editor_shape_presets.gd
allow: prototypes/09_strategy/tests/editor_shape_presets.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 1. 目的
「なだらかな丘」「土手」「棚田」のような形と設定のひとまとまりに名前を付けて保存し、次からは選ぶだけにする（設定が多くても毎回いじらずに済むように）。

## 2. データ
- 組み込み：`data/editor/shape_presets.json`（新規。リポジトリに入れる）。`{"format": "vahren-shape-presets", "version": 1, "presets": {名前: {"kind", "radius", "height", "mode", "snap_step", "curve": to_points の形}}}`。中身：「なだらかな丘」(revolve, 12, 24, max, 1, hill)・「とがった山」(revolve, 10, 40, max, 1, peak)・「台地」(revolve, 14, 20, max, 1, plateau)・「すり鉢」(revolve, 10, -16, min, 1, hill)・「土手」(sweep, 3, 10, max, 1, bank)・「棚田」(revolve, 16, 30, max, 6, steps)・「画面端からの丘」(edge, 1, 40, max, 1, hill)。
- 自分の形：`user://shape_presets.json`（同じ形）。組み込みと同じ名前は自分の方が勝つ。
- `scripts/editor/shape_presets.gd`：`static func load_all() -> Dictionary`（組み込み＋自分。名前の文字の順）・`static func save_user(name: String, preset: Dictionary) -> String`（名前が空・組み込みと同じ名前は「上書きしますか」ではなく、そのまま自分の方に保存してよい。空の名前はだめ）・`static func remove_user(name) -> String`（組み込みは消せない）・`static func is_builtin(name) -> bool`・`static func from_tool(tool) -> Dictionary`・`static func apply(tool, preset)`。
- 試験は `user://` を汚さないよう、保存先のパスを差し替えられるようにする（`static var user_path := "user://shape_presets.json"`）。

## 3. 道具の画面
`tool_shape.gd` の `build_quick` の左端に「形」の選択（OptionButton）。選ぶと設定とカーブが変わる。`sections` に「形の保存」区画：名前の入力と「今の設定を保存」「消す（自分の形だけ）」。

## 4. 試験で確かめること
1. `load_all` に組み込みの 7 つがある。名前の順。
2. 各組み込みを `apply` すると道具の kind・radius・height・mode・snap_step・カーブが JSON の通り。
3. `from_tool` → `save_user` → `load_all` → `apply` で同じ設定に戻る（カーブの点も）。
4. 空の名前はだめ。組み込みと同じ名前で保存すると、`load_all` はその名前で自分の方を返す。`remove_user` するとまた組み込みが見える。
5. 組み込みは `remove_user` で消えない（理由の文字列）。
6. 保存先を一時パスにした試験で、最後に一時ファイルを消す（`user://shape_presets.json` は変えない）。
7. 道具の画面：「形」の選択に 7 つ以上。選ぶと設定が変わり、カーブの窓も変わる。
8. 「棚田」で作ると、刻み 6 の段々になる（高さが 6 の倍数で、4 種類以上の高さ）。
9. ERROR・leaked が出ない。

## 5. 確認の手順
試験 → 今までの全部の試験と照合値 7 本 → 「形」の選択の写真 → `check_scope.py --base origin/codex/TASK-040-shape-tool` NG 0 → `git status` きれい。
