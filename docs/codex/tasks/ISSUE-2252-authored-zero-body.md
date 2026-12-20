# ISSUE-2252 指定寸法がゼロのコマで弾本体を描かない

確認済みの原作式2部品について、完全Ref・対象画像・明記した寸法と成長設定が一致した場合に解決後のコピーへ描画設定を付ける。明示falseは維持。実戦と下見で片方の指定寸法が0の弾本体を描かない。成長後、画像なし、術者画像、無関係な自作データ、衝突やHP、時間、配備・旧セーブは変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback_view.gd
allow: prototypes/09_strategy/tests/classic_zero_body_test.gd
allow: docs/codex/tasks/ISSUE-2252-authored-zero-body.md
allow: docs/codex/reports/2026-12-20_ISSUE-2252-authored-zero-body.md
```
