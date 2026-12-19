# ISSUE-2349：同時に置いた短いWAVを長尺の波形待ちにしない

[Issue #2349](https://github.com/ButaMonky/vahren-extension/issues/2349)、[作業宣言 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7855008347)。起点は #2459 統合後の `f6ec76e131012a1214fa6b2b0b5296eae4c6eb7c`。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_multi_wav_overview_first_pixels.gd
allow: docs/codex/reports/2026-12-19_ISSUE-2349-two-wav-first-overview.md
```

解析に残っている通常WAVが2本だけのとき、既存の増分読み取りの順番を交互にし、長尺が全体を読むまで短尺が待つ状態を避けます。1本、3本以上の未完、未完の非WAVが混じるときは既存経路。両波形の最終値・素材・選択・表示のON/OFF・再訪は保ちます。既存試験、再生、出音、取り込み600秒/容量、保存は変更しません。

同じ120秒と2秒のPCMを通常のドロップで投入し、短尺の**実際の波形**が長尺の完了より先に出ること、選択/別場面/再訪、非表示中の進行停止、再開と完成した波形の一致を一つの試験で確認します。描画なしの実行はロジックだけを測り、画面速度と分けます。