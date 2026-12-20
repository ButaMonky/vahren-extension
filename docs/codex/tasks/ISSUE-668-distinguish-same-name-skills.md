# #668 戦闘技の主一覧で同名の技を区別する

データ→人材→戦闘の技で、名前が同じ技にだけ小さな連番バッジを左に表示し、完全な技IDをツールチップに表示する。狭幅で名前の末尾が見切れても左の番号で区別できるようにする。元の一覧順で採番し、同じ状態の再表示で安定させる。固有名、metadata、選択、人材への割当、戻り先、履歴、保存、他画面を変更しない。

Keep the ItemList label identical to the skill name so the standard type-ahead search still works. Test T-key selection on the actual focused list, badge addition/removal on rename, and the existing person Undo/Redo.

通常画面で別IDの同名技と固有名を比較。狭幅・長い名前とID、割当後の同じ人材と既存Undo、同じ状態からの再読み込みを確認する。現用PCと既存作品を変更しない。

#668 comment-7883113697 / #228 comment-7883113999

```scope
allow: prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd
allow: prototypes/09_strategy/tests/editor_person_combat_skill_handoff.gd
allow: docs/codex/reports/2026-12-20_ISSUE-668-distinguish-same-name-skills.md
```
