# ISSUE-1646 プレビューの指定時間入力窓を起動元に出す

- 対応: [#1646](https://github.com/ButaMonky/vahren-extension/issues/1646)、第1段階 [#1563](https://github.com/ButaMonky/vahren-extension/issues/1563)。Dot 4番、枝 `dot/1646-preview-seek-dialog-owner`、起点 `ffb17c75bd171fda5bb340c0c841edbca70d1682`。[#228 限定担当と許可](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7797898556)。
- 既存仕様 [プレビューの再生バー](ISSUE-1646-scrub-menu.md) と [目盛りと指定時間に移動](ISSUE-1645-ruler-seek.md) の接続に限る。プレビュー編集のシーク部・再生ボタンの右メニューから「指定時間に移動」を選ぶと、再生メニューは起動元に出ても、入力窓は時間軸の所属Windowに出る。両方統合時は同じ窓なので見えない。
- この2か所から開いた入力窓だけ、実際の再生操作列を所有するWindowに表示する。ダイアログの見た目・寸法、秒と0起点コマの換算、確定・取消、編集再生の停止・同期、作品・履歴・保存、時間軸と独立プレイヤーの既存入力経路は変えない。共通TimeDialogやEditorには変更しない。AviUtl2の完全同一は対象外。
- 合格: 論理1920×1080、1366×768。再生バー/再生ボタンそれぞれで、両方統合・プレビューのみ分離・時間軸のみ分離・両方分離のWindowの所属を検査。60fpsの4秒/240コマと1.25秒/75コマの表示、設定確定・取消、既存の再生/範囲、別窓の時間軸/独立シーン再生とその時刻の独立、作品・Undo・変更印の不変を対照。合成入力とWindows実窓/物理入力を分け、正式試験、範囲検査、独立レビューと最新CIを経る。

```scope
allow: docs/codex/tasks/ISSUE-1646-preview-seek-dialog-owner.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_context.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_seek_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_scrub_menu.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1646-scrub-menu.md
```
