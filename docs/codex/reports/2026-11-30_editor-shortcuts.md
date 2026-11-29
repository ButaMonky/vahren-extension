# ショートカットの表示と地図の移動

## まとめ

高さ・地形のメニュー右端、メニューと道具箱のマウスオーバー説明に、実際の割り当てを表示した。グループを右クリックして選ぶときも道具のキーが分かる。等倍は高さで 1、地形で Alt+1。地形パレットの先頭10枚では選択用の数字も案内する。

![実画面の選択メニュー](images/editor-shortcut-menu.png)

## 操作と確認

| 操作 | 結果 |
| --- | --- |
| 筆にポインターを置く・選択メニューを開く | 筆は P、すべて選択は Ctrl+A、解除は Ctrl+Shift+A。割り当てのない項目は空欄。 |
| 道具ボタンを選んで矢印を押す・押し続ける | 以前はボタンのフォーカス移動が先に入力を取り、地図側はキーのリピートを無視していた。修正後は一押しで48画面ピクセル、Shift併用で192ピクセルずつ移動。 |
| 点やレイヤーを編集中に画面だけ動かす | Ctrl+Alt+矢印。通常の矢印は点やレイヤーを動かせる。文字入力中はどちらでも地図を動かさない。 |
| 2画面で連動を外し、左右それぞれで移動 | 真上・斜めとも操作中の画面に反映。もう一方の中心は保持。 |

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| editor_shortcut_hints | 20 | 0 |
| editor_gimp_keys | 112 | 0 |
| editor_menu_merge | 166 | 0 |

起点 `7dcdcb4`。ブランチ `codex/editor-shortcut-hints`。

範囲検査

```text
OK  docs/codex/reports/2026-11-30_editor-shortcuts.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/editor-shortcut-menu.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/editor_main.gd（許可：prototypes/09_strategy/scripts/editor/editor_main.gd）
OK  prototypes/09_strategy/scripts/editor/empty_workspace.gd（許可：prototypes/09_strategy/scripts/editor/empty_workspace.gd）
OK  prototypes/09_strategy/scripts/editor/height_commands.gd（許可：prototypes/09_strategy/scripts/editor/height_commands.gd）
OK  prototypes/09_strategy/scripts/editor/height_workbench.gd（許可：prototypes/09_strategy/scripts/editor/height_workbench.gd）
OK  prototypes/09_strategy/scripts/editor/height_workbench_catalog.gd（許可：prototypes/09_strategy/scripts/editor/height_workbench_catalog.gd）
OK  prototypes/09_strategy/scripts/editor/map_overlay.gd（許可：prototypes/09_strategy/scripts/editor/map_overlay.gd）
OK  prototypes/09_strategy/scripts/editor/selection_extras.gd（許可：prototypes/09_strategy/scripts/editor/selection_extras.gd）
OK  prototypes/09_strategy/scripts/editor/terrain_palette_view.gd（許可：prototypes/09_strategy/scripts/editor/terrain_palette_view.gd）
OK  prototypes/09_strategy/tests/editor_shortcut_hints.gd（許可：prototypes/09_strategy/tests/editor_shortcut_hints.gd）
結果：OK 12 件、NG 0 件
```
