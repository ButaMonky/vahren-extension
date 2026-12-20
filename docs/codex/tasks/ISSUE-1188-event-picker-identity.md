# ISSUE-1188 編集する同名イベントの見分け

- #1188 comment-7883685569・#228 comment-7883685888。イベント選択の表示だけ。比較基準 4a7153a5。
- 同名のイベントにだけ小さい候補番号のアイコンを添え、候補と選択済み欄のホバーに完全なイベントIDを表示する。番号は画面の候補順で、作品IDは変えない。標準Popupの項目文字は元の名前そのままにし、頭文字と複数文字入力、上下、Enterを保つ。
- 選択・改名・入力のUndo・作品データ・通常遷移、別名、場面を検索する機能・参照から戻る機能を変更しない。現在使われている版は触らない。
- 素材なしWindows作者画面で同じ長い名前と違うID、異名対照、入力での改名と元に戻す、通常のキー検索・選択の試験を行う。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_1188_event_picker_duplicate_names.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1188-event-picker-identity.md
```
