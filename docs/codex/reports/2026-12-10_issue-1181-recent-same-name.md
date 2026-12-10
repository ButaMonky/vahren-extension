# #1181 最近開いた地図：同じファイル名の別フォルダーを見分けられない

## 決めたこと
- 「ファイル → 最近開いたファイル」で、**同じファイル名が2つ以上あるときだけ**、見分けがつくところまで上のフォルダー名を足して出す：`valley.work.json　（…/北の谷）`。フォルダー名まで同じなら、さらに上まで足す（`…/作品A/maps`）。最大6段。
- ひとつだけの名前は今までどおりファイル名だけ。フルパスの説明（ツールチップ）と Ctrl+1〜9 のキー、項目の番号（選んだら正しいファイルが開く）はそのまま。Windows の `\` 区切りでも見分ける。

## 変えたファイル
- `scripts/editor/height_workbench.gd`（`recent_labels()`）
- `tests/editor_recent_same_name.gd`（新しい試験）

## 試験
editor_recent_same_name 6/0、editor_menu_merge 175/0、editor_empty_workspace 42/0、editor_map_tabs 86/0。
