# #496 常に効く技で使用中の効果を削除しない

通常の「効果を作る」の既存使用中チェックへ、同じ作品の `kind=passive` の構造化 `statuses[].id` の文字列完全一致のみ追加する。既存の命中時使用と同じ技名を出し、削除確認や作品変更へ進まない。未使用、内蔵、取消、別の技、同じ文字列の部分一致、Lua、地形、保存形式、現用版は対象外。

通常の画面操作で、修正前は使用中なのに削除確認へ進み作品内の技を無効にすること、修正後は明示拒否し作品の検査を維持することを対照。既存の命中時使用による拒否と未使用の取消・削除、内蔵の保護も確認する。

登録: #496 comment-7882889512 / #228 comment-7882889784。関連 #668 は参照のみ。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd
allow: prototypes/09_strategy/tests/editor_scenario_effect_ux.gd
allow: docs/codex/reports/2026-12-20_ISSUE-496-protect-passive-effect-delete.md
```
