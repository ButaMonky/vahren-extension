# ISSUE-1139 通常会話本文と履歴再生に声の設定を反映する

管理: #1139 comment-7881274913 / #228 comment-7881275132。基点 865cfd23432970719e8d2e5f043d1b1b778260f3。

通常戦略の旧形式会話本文とその履歴の専用AudioStreamPlayerのみ。#2615で導入した通常プレイの明示opt-inと既存の声の設定を再利用し、各再生直前と再生中に100/50/0を線形で一度反映する。履歴中も音量を反映するが、本文の停止・位置・復帰、履歴を閉じた時の停止、次の台詞を表示する処理は変更しない。作者下見、分類付きCanvas、通常戦闘、既存Native、作品データと保存は対象外。外部素材を使用しない。

```scope
allow: docs/codex/tasks/ISSUE-1139-runtime-dialogue-voice-settings.md
allow: docs/codex/reports/2026-12-20_ISSUE-1139-runtime-dialogue-voice-settings.md
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/tests/check_issue_1139_runtime_dialogue_voice_settings.gd
```
