# ISSUE-2589 MP3帯を移動・右端伸縮したときの確定停止を解消

担当5番。起点 `0e1918f3038a29a753994cf8c3e0df95eca771e4`、branch `codex/2589-mp3-drag-release`。親 #2349、WAV対応 #2578、初波形 #2587。

準備済みの通常外部MP3帯を同一選択のまま同じレイヤーで横移動または右端伸縮する場合に限り、設定欄の作り直しを省く。必要な表示内容は更新し、未準備・参照変化・別レイヤー・別選択・台詞・ループ・他形式は既存処理を維持する。音声資源、波形処理、操作履歴、保存形式は変更しない。Windows実画面で横と右、長尺4本、未準備・別レイヤー・参照差し替え・WAV/Ogg・台詞/ループを前後比較する。

```scope
allow: docs/codex/tasks/ISSUE-2589-mp3-drag-release.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_mp3_drag_release.gd
```
