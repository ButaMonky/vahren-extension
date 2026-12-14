# #1645 操作結果で目盛りと段が動かないようにする

第1段階、wave1226、83a6da66。提供されたAviUtl2 2.1.21aテキスト選択画面では再生ボタン直下に時間目盛りが続く。開発版は操作結果の行が挟まる。既存の下端の時刻・場面情報と重ならないように案内を移す。全文はツールチップと既存ログに残す。これは開発版での案内の保持方法。通常・長文・消去・選択操作、解像度2種、実画面比較、独立レビューとCI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_status_meter.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_stable_origin.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-stable-origin.md
allow: docs/codex/reports/images/issue-1645-stable-origin.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
