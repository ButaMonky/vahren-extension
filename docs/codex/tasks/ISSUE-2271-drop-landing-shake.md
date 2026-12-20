# ISSUE-2271 落下技の指定部品は着地で一度だけ画面を揺らす

- 起点 `1334d60f180873e7d40ee0c37c972a0fedce43fc`。枝 `dot/2271-drop-landing-shake`。関連 #2271 のうち銀龍で再現した揺れの時機だけを対象とする。
- `shake_on_drop_landing` を真偽値 true として指定した正速度・正高さの `drop` 部品だけ、最初に着地した刻みで既存の画面揺れを1回適用する。消えた弾は着地と見なさず、初期化・巻き戻し・データ欠落の復帰で再発しない。未指定の技は従来どおり。
- 指定部品は技登録時に索引へ入れ、該当のない戦闘では全弾の追加走査をしない。揺れの大きさ・持続・画面外の扱いは既存処理を使う。落下角度・アニメ・命中・保存・DLL・既存配備データは変更しない。
- 受入：同じ落下入力で発火が初出から着地に移り、回数は1回のまま。複数部品、同一刻みでの再描画、空中消失、リンク欠落、未指定の実技も対照する。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_2271_drop_landing_shake.gd
allow: docs/codex/tasks/ISSUE-2271-drop-landing-shake.md
```
