# ISSUE-2349 WAV帯の横移動・右端伸縮の確定を軽くする

確認済みWAVの通常帯で同じ帯を操作するとき、既に開いている時間設定欄を再利用する。同じ段の横移動と右端に限定し、音源・波形・保存・履歴とUndoを維持する。ループ、台詞、結合、左端、段間移動、素材の検査、最初の波形の表示時間は対象外。

```scope
allow: docs/codex/tasks/ISSUE-2349-wav-drag-reuse.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_2349_wav_drag_reuse.gd
```
