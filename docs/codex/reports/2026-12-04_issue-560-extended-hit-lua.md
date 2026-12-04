# #560 技の実命中で使えるLuaの拡張

## 1. まとめ

| 項目 | 結果 |
| --- | --- |
| 貫通弾・光線・跳弾・連鎖・範囲・設置 | 6種類すべて、命中時のLuaを編集・保存できる。既存の命中イベントから、当たった敵に状態を付ける。 |
| 複数回発動 | 範囲と設置の実命中ごとにLuaを呼ぶ。味方・範囲外、倒れた相手と景観物に状態を付けない。 |
| 追尾弾の派生 | 追尾弾は弾のLua、派生した設置は参照先の設置技のLuaを呼ぶ。追加の飛沫は両者のLuaを呼ばない。 |
| 途中保存 | 派生が始まる前の保存から同じ本文で再開し、次の実命中で状態が付く。派生側の本文を変えた戦闘は再開を拒否する。 |

![作者が付けた技名とLuaの試し実行](images/2026-12-04_area-hit-lua.png)

## 2. 変更点

- `combat_skill.gd` で、敵への命中で状態を付けられる技にLuaも許可。回復と召喚は対象外。
- `battle_sim.gd` で既存DLLの該当する戦闘機能を確認し、実際の命中にその技のLuaを結び付ける。追尾弾の設置には別の本文を結び付ける。新しい公開関数はありません。
- `combat_skill_editor.gd` のLua編集画面の見出しに、作者が付けた技名を表示。
- 既存 `check_skill_hit_lua.gd` の「Luaを受け付けない技」の例を、今回対応した設置技から、敵への命中のない回復技に変更。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 実戦の6種類・追尾からの派生・途中保存 | 24 | 0 |
| Windows 1920×1080で範囲技を作成、試し実行、保存、再読込 | 10 | 0 |
| 既存の命中Lua | 39 | 0 |
| 既存の槍突きLua | 9 | 0 |
| 既存の追尾弾と飛沫 | 27 | 0 |
| 既存の複数回範囲技 | 12 | 0 |
| 既存の途中保存 | 26 | 0 |

実装前の実戦試験は成功6、失敗14でした。実画面の試験は範囲技にLuaの入口がないことを検出し、成功2、失敗1でした。C++、DLL、地図の読み書きは変更していません。

1. 戦略地図の「技を作る」で範囲技を追加して「Luaを書く…」を押す。
2. `if hit_damage() >= 12 then apply_status("poison") end` を入力する。
3. 試しのダメージを11と12にして「試す」を押し、結果が切り替わることを確認する。
4. Luaを保存し、人材に割り当てて戦闘で試す。

発動前や味方への回復、召喚を起点にしたLuaは別の作業です。この作業のLuaで使える変更操作は、当たった敵への状態付与です。

## 4. 作業場所

作業ブランチ `codex/skill-hit-lua-routes`。開始コミット `027ae21dfbb0c3e76d74fd2120409839c5ac0539`。

## 5. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-560-extended-hit-lua.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_area-hit-lua.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_extended_skill_hit_lua.gd（許可：prototypes/09_strategy/tests/check_extended_skill_hit_lua.gd）
OK  prototypes/09_strategy/tests/check_skill_hit_lua.gd（許可：prototypes/09_strategy/tests/check_skill_hit_lua.gd）
OK  prototypes/09_strategy/tests/editor_extended_skill_hit_lua.gd（許可：prototypes/09_strategy/tests/editor_extended_skill_hit_lua.gd）
結果：OK 8 件、NG 0 件
~~~
