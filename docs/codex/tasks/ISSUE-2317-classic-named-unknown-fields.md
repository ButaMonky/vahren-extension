# ISSUE-2317 名前参照を展開した部品の未知欄も診断する

対象は classic_skill.gd の fire_graph が今回の発火のために展開した未登録の部品に限る。直接指定、未登録の名前参照、直接指定した子からの未登録名前参照で、既存の未登録欄一覧に同じ名前が一度ずつ載るようにする。警告の並びを一定にし、同じ送信元・同じ未知欄の繰り返し発火は既存の重複防止を使う。正規名と登録済みの短い経路は現行どおり。未知欄は引き続き保持し、補正・自動有効化・拒否しない。

発射有無、変換済み部品、通常と未知欄併記のHPを比較する。保存形式・未知欄の保存、既存の版差や別の名前解決エラー、発射処理・BattleNativeは変更しない。現用・配備なし。

管理記録 #2317 comment-7882336303 / #228 comment-7882336490。起点 11871f79296446147be246f2e114b228a513d09b。枝 dot/2317-classic-named-unknown-fields。

```scope
allow: docs/codex/tasks/ISSUE-2317-classic-named-unknown-fields.md
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/tests/check_issue_2317_named_unknown_fields.gd
```
