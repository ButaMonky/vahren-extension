# #1625: 埋込み窓へ移った図形Xのドラッグを終了する
[#1625観測と範囲](https://github.com/ButaMonky/vahren-extension/issues/1625#issuecomment-7884169299)／[#228登録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7884169690)。起点 `94d15f18385dd1e6748c50058996639f28db76ca`。#2336の保持色は別件で扱わない。

既存の通常作者・キーなし図形の固定X横棒が保持中に、所有Windowから同じ階層の埋込み子Windowへフォーカスが移った実経路だけを扱う。捕捉を解除し、見えていた値までを既存編集グループで確定する。差分なしは履歴0、差分ありはUndoできる1件。対象の所有Window・クリックの所有者・操作IDが同じ場合だけ終了する。解放遅延や新しいドラッグ、クリックだけのときの数値欄、普通の同窓フォーカス、直接入力のEsc、子WindowのEsc、通常ドラッグ、他軸/キーの扱いは維持。別OS窓、物理クリック、汎用数値部品、保存、色、現用品は対象外。

既存Windows画面と同じプロパティ欄へ合成押下・移動、埋込み子で解放・Esc、復帰後のボタンなし移動と次操作、Undo/Redoを採点。差分0、所有者/操作IDのずれ、普通の直接入力Escと他軸を負対照にする。修正前後で同一専用試験を使用し、結果・制約を報告する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_track_bar.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_object_x_drag_window_focus.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1625-object-x-drag-window-focus.md
```
