# #1645 選択済み帯の中間点を左押ししたときの対象段

起点 `a34125997706d4e72a8acc9fc0b3ba5072e17278`。[担当管理 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7817878893)。[帯の単クリックと段の選択](ISSUE-1645-click-focus.md) の既存仕様は変更しない。

- 単クリックのフォーカスは有効、帯クリック時のレイヤー選択は無効で、すでに選択済みの帯の中間点をタイムラインで左押ししたときは、その前の明示的な対象段を消さない。編集メニューと追従中のレイヤー設定欄は従前の段を保持する。設定対象を固定している欄は既存の固定先を保つ。
- レイヤー選択ON、まだ選択していない帯の中間点、右ボタン、選択対象、帯・点の位置やドラッグ、各レイヤーの鍵・関連コマンド、時刻、履歴、描画、保存、本編は変更しない。鍵ボタンの後続操作のみ対象の1段を従来どおり変更し、一度で取り消せる。
- 2論理寸法の実コントロールに合成入力を送り、帯本体を押してから中間点を一度左押しする前後、レイヤー設定の追従ON/OFF、別帯の点に直接入る対照、鍵ボタン・Undoと第三段の不変を確認する。Windowsの物理入力、実画素、AviUtl2の同操作はこの修正の検証とは別扱い。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_click_focus.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-click-focus.md
```
