# ISSUE-1647 統合パネルの開閉で別の入力欄のフォーカスを失わない
- 対象: [#1647](https://github.com/ButaMonky/vahren-extension/issues/1647)。担当: Dot 5番。起点 `788497b87d395f41359c227167db33eac5665e73`、枝 `dot/1647-integrated-panel-focus`。[#228 承認・順序](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7796887032)。
- 既存 [全18パネルの表示と分離](ISSUE-1647-window-roundtrip.md) のうち、統合枠の表示メニューから開閉したときだけを扱う。#2272 の `popup_at_panel`、分離・結合の窓管理、レイアウト保存、Tabの順番、テキスト/素材の編集、作品の保存は変更しない。
- 現EXの再現: 素材一覧1〜3を統合表示し、3のパス欄を選ぶ。2を一度閉じ、3のパス欄を改めて選んで2を再表示すると、無関係の3からフォーカスが外れる。Shift+Tabが本来の素材一覧ではなく本文へ行き、そのまま押すと本文にタブが入り、作品の履歴に積まれる。AviUtl2の完全同一を主張する修正ではない。

## 合格条件
1. 開閉の直前にフォーカスしていた「同じ画面内の、対象と別の、見えている統合パネル」の同じControlが、一時的に外れて再配置された場合だけ戻す。レイアウト直後に別な入力先が明示的に選ばれたときは、その選択を優先する。閉じたパネル自身、最初にフォーカスなし、対象が非表示や交換済み、別窓やPopupの明示フォーカスは取り戻さない。判定は同じ `Viewport` とパネル識別子で行い、他窓を前面にしない。
2. 表示メニュー相当の `_set_open` と、実際のキー入力を使用する。前後の素材一覧のTab／Shift+Tab、一覧内の文字選択、意図した本文入力とUndo、作品・時刻・選択・履歴・変更印不変を確認する。別の `Window` と所有のある `Popup` は別判定とし、GodotのフォーカスとWindowsの物理フォーカスを混同しない。
3. Godot 4.7.2、Dummy音声、1920×1080・1366×768。旧版で対象の失敗、新版で同じ試験を通す。既存ウィンドウ往復試験、独立レビュー、最新版CIを確認してから取り込む。実画面の確認ができなければ明記する。

```scope
allow: docs/codex/tasks/ISSUE-1647-integrated-panel-focus.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1647_integrated_panel_focus.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1647-integrated-panel-focus.md
```
