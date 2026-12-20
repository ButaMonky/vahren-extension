# ISSUE-2229 最後の命中光が消えたフレームを描き直す

最後の命中光の寿命が尽き、他の弾やアイコンもないときに残る描画を消す。直前のフレームに命中光があった場合だけ従来と同じ描画パスへ再描画を依頼する。光の寿命・座標・色・ダメージや実データ、追従・8枠制限・旧セーブは変更しない。実GPUの画素を素材なしテストで照合する。

```scope
allow: docs/codex/tasks/ISSUE-2229-final-flash-redraw.md
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2229_flash_erase_gpu.gd
```
