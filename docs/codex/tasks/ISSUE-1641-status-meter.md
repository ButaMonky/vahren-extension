# #1641 ステータスバーと音量レベルメーター
Codex wave1226/vahren-extension、#1563 工程1並行。実機2.1.21a baseline と表示メニュー記録に基づき下端の青い時刻・フレーム・場面・解像度・fps・音声情報と下見横の左右メーターを実装する。エディターの下見だけを対象とする。隔離無音で時刻と表示の切替、左右の実音量、終了時の解放を確認。上部メニューバーの残りは後続。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_status_meter.gd
allow: prototypes/09_strategy/tests/editor_issue_1641_status_meter.gd
allow: docs/codex/reports/images/issue-1641-status-meter.png
allow: docs/codex/reports/2026-12-13_ISSUE-1641-status-meter.md
```
