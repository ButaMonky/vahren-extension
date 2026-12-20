# ISSUE-2178 A1 戦闘の文字だけの台詞で次の音声を消さない

明示原作設定がある場合のみ、音声なしの台詞では同陣営の次の音声までの待ちを設定しない。既存の先行台詞、窓、通常動作、戦闘結果と既定の挙動は維持する。生素材、配備、旧セーブ、A3/A4の時計・確率修正は対象外。

```scope
allow: prototypes/09_strategy/scripts/battle_talk.gd
allow: prototypes/09_strategy/tests/check_issue_2178_silent_voice_gap.gd
allow: prototypes/09_strategy/tests/check_issue_2178_silent_voice_gap_battle.gd
allow: docs/codex/tasks/ISSUE-2178-a1-silent-line-voice-gap.md
allow: docs/codex/reports/2026-12-20_ISSUE-2178-a1-silent-line-voice-gap.md
```
