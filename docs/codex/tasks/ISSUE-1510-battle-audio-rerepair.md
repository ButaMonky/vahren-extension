# ISSUE-1510 配布後に壊れた戦場演出の音声を再修復する

担当 Codex。起点 `d7a05c76`、枝 `codex/1510-battle-audio-rerepair`。親 #1137、#1160、関連 #228。先行 #1426、#1429。

- 既存の戦場音源修復試験で配布・移設したWAVを試験フォルダー内で破損させ、通常の作品検査と修復窓から該当する拠点・音の帯を選び直す。
- 再検査・別名保存を経て再配布し、旧配布版と差し替え元を外す。
- 移設後の通常の戦略シーンから対象拠点に出撃し、戦場演出の修復WAVと別の正常WAVが実際に再生状態になることを試験する。製品コードとUIは初回範囲外。

```scope
allow: prototypes/09_strategy/tests/editor_issue_1426_battle_cutscene_audio_repair.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1510-battle-audio-rerepair.md
```
