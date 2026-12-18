# ISSUE-2443：本線の共通処理で通常文字の色調と付加縁取りを有効化

[作業順 #2443](https://github.com/ButaMonky/vahren-extension/issues/2443)、[範囲申告 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7853864830)、[既存試験の保護](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7853957654)。起点は #2454 統合後の `b0bf31c298f88fb123dfe49c441548acfeb3324f` です。旧 Draft #2451 は重ねません。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_filter_chain.gd
allow: prototypes/09_strategy/shaders/cutscene_outline_horizontal.gdshader
allow: prototypes/09_strategy/tests/cutscene_object_filters_a_media.gd
allow: docs/codex/reports/2026-12-19_ISSUE-2443-object-filter-single-chain.md
```

- 通常文字の色調補正、普通画像・図形・通常文字の付加「縁取り」を、本線の一つの効果処理に接続します。既存の固有縁、色調・影・別影、#2454 の色フィルタ9種・物の中心・パターン読込、設定行順と透明度を保ちます。文字への新9種の一括適用はしません。
- 停止中のプレビュー倍率とパンを変えても、対象文字が元の座標系で再配置されること。効果なし、OFF、幅ゼロ、未対応パターンは元の挙動を維持します。
- 単色の通常文字と通常素材の編集・再生を対象にし、話者や台詞の専用描画、特殊な合成、グループ、音声、作品保存、動画エンコード、描画面の局所化は変更しません。
- 既存の #2452 と #2454 の試験に触れず、通常メニューと追加の画素対照を確認します。構文・実描画・終了・通常試遊を分け、合格を流用しません。

公式の親に #2448 統合後の `debd6b55` を使用します。帯ドラッグの既存実装は変更しません。

#2458 `dfa06ba3` 上でも既存ぼかし・光・サイズ固定、物の矩形とパターン読込をそのまま保持します。既存の 92/110/160 試験は変更しません。
