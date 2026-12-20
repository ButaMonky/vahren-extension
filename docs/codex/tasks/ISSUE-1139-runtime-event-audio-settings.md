# ISSUE-1139 通常プレイの演出音にプレイヤーの音量を反映する

管理記録: #1139 comment-7881102811 / #228 comment-7881102976。実行起点 0c84b76ff0443a4f513978321c902e112f2cc6cb。

通常戦略のイベント・通常戦闘の戦場演出のCanvasで、明示分類された音楽・効果音・台詞だけを対象に、既存設定 100/50/0 を線形で一度適用する。再生中の変更も次の更新で反映する。作者下見、未分類、通常会話専用の再生、既存Native、素材/保存、Godotバス構成を変更しない。作品の音量・ダッキング・パンを維持する。Dummyミキサーの合成音で通常経路を比較する。

```scope
allow: docs/codex/tasks/ISSUE-1139-runtime-event-audio-settings.md
allow: docs/codex/reports/2026-12-20_ISSUE-1139-runtime-event-audio-settings.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_main.gd
allow: prototypes/09_strategy/scripts/gimmick_view.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/tests/check_issue_1139_runtime_event_audio_settings.gd
```
