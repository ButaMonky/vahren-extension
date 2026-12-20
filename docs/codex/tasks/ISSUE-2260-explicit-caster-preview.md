# ISSUE-2260 術者を明示した場合だけ技の下見に術者画像を渡す

- 起点 `41b985fc216161f0a137a0e6a1151337cbc69c53`。#2260のうち、明示人材の編集画面と技能下見だけ。人材画面から技を開いたとき、あるいは技画面で人材を明示的に選んだときの `image=@@` に、その人材のチップを表示する。複数の術者が共有する技を一般の技一覧から開いても、術者を推測しない。
- 指定解除で従来の四角表示に戻る。停止中にも通常・加算・テクスチャ加算を同じ刻みに再描画。旋回/左右反転、撃つ位置、戦闘・保存・正式配備と素材は触らない。本人画像がない場合も既存の代替描画を維持する。
- 受入: 同じ停止フレームで選択と解除の各再描画。実配備をコピーした人材入口でA/B切替、解除、元画面への復帰、一般一覧の推測なし、全画像座標/αとシナリオ・命中ハッシュを比較。原作の通常戦闘向きやGPUは範囲外。

```scope
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_editor.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback_view.gd
allow: prototypes/09_strategy/tests/check_issue_2260_paused_preview.gd
allow: docs/codex/tasks/ISSUE-2260-explicit-caster-preview.md
allow: docs/codex/reports/2026-12-20_ISSUE-2260-explicit-caster-preview.md
```
