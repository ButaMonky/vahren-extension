# ISSUE-1426 戦場内の演出音源が読めないときに修復する

- 担当 Codex。起点 `5a30dc0ad20dd9df1a454d1bceabb628f53bc8ad`、枝 `codex/1426-battle-cutscene-audio-repair`。親 #1137、関連 #668・#1160、先行 #1425。
- ゲーム用地図に埋め込まれた演出の音の帯で、WAV・OGG・MP3 の欠落と読めない状態を区別し、通常の作品検査から既存の修復窓へ進める。同じ地図を複数の拠点が使っても単独修復は選んだ拠点の地図コピーだけに適用する。元の地図と音声、別の帯の参照を保持する。
- 既存の相対パス制約を保持する。壊れた音源を参照する配布と同梱地図の厳格読込を止める。編集用読込で修復を続け、移設した地図の通常戦闘の演出から正常な同梱音を読み込めることを照合する。
- 音の帯のみ対象。台詞の声、画面設計、地図やセーブの形式は変更しない。専用・関連試験、範囲検査、独立レビュー、本線取り込みを記録する。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/editor_issue_1426_battle_cutscene_audio_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1426_battle_cutscene_audio_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1426-battle-cutscene-audio-repair.md
```
