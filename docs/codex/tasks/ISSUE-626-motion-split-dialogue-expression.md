# #626：同じ動きの立ち絵を分割した右片で表情を保つ

正式起点 `50779097732b1e82d9b22d29dbab60abc30c2135`。[#228 担当範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7843918798)。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/tests/acceptance/author_watergate_motion_split_expression.gd
allow: docs/codex/reports/2026-12-18_ISSUE-626-motion-split-dialogue-expression.md
```

台詞が分割前の動き素材の帯を指している場合、同じ動き素材を持つ分割右片もその表情を使う。元の帯が現存して同じ分割印とファイルを持つ場合に限り、右片に直接指定された表情（明示的な空も含む）があればそちらを優先する。別素材や静止PNG、元片が削除された場合、別の立ち絵には適用しない。

通常の立ち絵の描画用の表情だけを決める。作品の保存内容、台詞の指定、分割のIDやUndo、ほかの変形とグループ描画は変えない。

既存の水門会話の元データを読み込み、通常分割と実サンプラーを操作する。同じ素材の境界、1フレーム後、次の台詞の表情を含む3個の欠落を、既存の12対照と分けて旧版・候補で確認する。別素材・直接指定・元片削除・別役を保護。画素、物理入力、実音、保存の試験ではない。
