# ISSUE-1510 途中で切れた通常WAVを作品検査で修復対象にする

通常WAVのRIFF宣言サイズが物理ファイルより大きいときだけ、ゴッドーの短縮読込を成功にせず既存の外部音声修復へ返す。欠損と明確な破損の資料を別表示。正常WAV・RF64・OGG・MP3・配備データの変更なし。再配布した作品を別場所で開き、修復結果が通常戦闘の音に反映されるまでを既存経路で確認する。

```scope
allow: docs/codex/tasks/ISSUE-1510-riff-truncation.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd
allow: prototypes/09_strategy/tests/editor_issue_1426_battle_cutscene_audio_repair.gd
```
