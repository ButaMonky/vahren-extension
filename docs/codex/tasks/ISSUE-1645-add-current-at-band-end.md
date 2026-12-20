# #1645 現在のフレームに追加: 直前の帯との境界

正式担当: [#228 担当範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7822389589)
対象ブランチ: `dot/1645-add-current-at-band-end`

編集メニューで、同じ段の直前の帯の終了位置から、次の帯まで空きがあれば新しいオブジェクトを追加できる。配置可否を判定する占有区間は `[開始, 終了)` とする。現在位置が次の帯の開始と同じなら、その段には置けない。予約された段、場面の終了、次の帯までの最小長さ、置ける長さの制限は従来どおり。置いた帯の開始は現在のコマ、終了は希望の長さ、次の帯の開始、場面の終了のうち最も早い位置とする。

変更する判定は `cutscene_layers.gd::free_span` だけ。呼び出す空白メニューと編集メニューの追加可否、操作確定時（シーン参照の選択を含む）の置ける区間は同じ判定を使う。既存の汎用 `track_at`、帯のヒット判定、クリックによる選択、描画、移動・伸縮、ドラッグ＆ドロップの配置は変更しない。既存「現在のフレームに追加」の仕様・試験・報告には追記しない。

新しい専用試験では、2 種類の論理画面寸法で、編集 Popup と追加 Popup の項目選択を実入力で通す。直前の帯の終了コマとその次のコマ、帯の中、次の帯の開始、隙間のない段、予約済みの空段を区別する。追加は 1 履歴であり、Undo/Redo が元の帯を変えないことを確認する。配置確定前に段が予約された場合は、表示時に有効だった項目からも追加しない。汎用ヒット、場面末尾、短い隙間は別に確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_add_current_at_band_end.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1645-add-current-at-band-end.md
```
