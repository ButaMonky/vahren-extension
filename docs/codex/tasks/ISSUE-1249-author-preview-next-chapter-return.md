# #1249：次章の下見で選べる回答がなければ編集へ戻る

対象起点：[0480f86](https://github.com/ButaMonky/vahren-extension/commit/0480f86a10537997a5ce16d665f5944a9c7543b2)。本件は[#1249](https://github.com/ButaMonky/vahren-extension/issues/1249) の作者下見側の限定事項。[担当範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7833929173)。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1249-author-preview-next-chapter-return.md
```

## 変更する挙動

正常な章を下見し、結末の［閉じる］から次章へ進んだとき、選べる選択肢が1件もない場合は、下見に理由と［編集に戻る］を表示する。既存の下見終了通知を1回だけ送る。分岐の選択や章の続きは記録せず、同じ編集画面に戻る。選択中の章・場面・未保存の本文と変更状態をそのまま残し、再編集できる。

実装は `ScenarioEventView` が選択肢の場面を表示し、有効候補ゼロかつ作者下見のときだけ。空欄の定義、開いた次章の状態、章遷移ロジックは変更しない。

## 変更しない挙動

通常の本編・登録ゲーム・試遊に作者用の操作は出さない。該当する古い作品は従来の［物語を中断して戦略地図へ］へ戻る。選べる選択肢がある場面、直接開始する下見の空欄検査、Esc、配布、制作中の保存、台本の形式、他の画面や設定は変更しない。

## 受け入れ

同じ作品で旧版の意図した差（戻る操作なし）と修正版の［編集に戻る］、一度だけの終了、未保存本文の再編集を確認する。有効な回答の章と登録ゲームでの旧動作を別に確認する。本編の既存18項目と配布の既存8項目を同じ変更候補に対して独立実行する。ボタン信号・ゲームの状態、物理入力・実画素は別に扱う。
