# #1497 原作式の技 段階7：専用の編集画面（報告）

担当：Claude Duet　仕様書：docs/codex/tasks/CLASSIC-SKILL.md §5 段階7

## 作ったもの
- `scripts/strategy/classic_skill_editor.gd`（新規）：技の制作画面で原作式の技を選ぶと出る専用の欄。
  - 真ん中の列：**部品の木**（入口から「当たったら」「終わりに」「〇コマごと」などで出す部品をたどる。輪は「↩ 上に戻る」、2回目は「上と同じ」、別の技の部品は青、入口から届かない部品は別にまとめる）、部品の追加・入口にする・消す。
  - 真ん中の列：**再生**（撃ち手が的へ技を1回使う5秒ぶん。ゆっくり再生と刻みの選択つき）と **「Lua で書くと」**（読み取り専用、「写す」ボタン）。
  - 右の列：**選んだ部品の欄**。`classic_skill.gd` の FIELDS をまとまり（基本・当たり方・つなぎ・弾の出し方・回復・動きの型・見た目・大きな機能）ごとに出す。戦闘でまだ効かない段階の欄は「保存だけ」と出して畳む。表に無い欄は消さずに残して知らせる。
  - 部品の名前を変える・消すと、この技とほかの技の「技ID#部品名」の参照も直す（入口の部品は消せない）。
- `scripts/strategy/classic_skill_playback.gd`・`classic_skill_playback_view.gd`（新規）：再生の記録と絵。弾の動きと当たりは本番と同じ C++（BattleNative）に任せる。作者の Lua は動かさない。
- `scripts/classic_skill.gd`：欄のまとまり `field_groups()`、部品の順 `part_order()`、`lua_text()`（§4 の書き方の文字。段階5 の Lua の関数はこの形に合わせる）。`resolve()` の戻り値に部品の名前の一覧 `names` を足した（今までの欄は変えていない）。
- `scripts/strategy/combat_skill_editor.gd`：今までの「まだ直せません」のお知らせを専用の欄に置き換え、「技を追加」に「原作式の技を追加」（まっすぐ飛ぶ矢の部品1つから始まる。自作の数値）を足した。

## Lua で書くと（見本 bolt の場合）
```lua
-- 原作式の技「見本の雷の矢」（bolt）
-- 矢をまっすぐ飛ばす
local p_shot = shot{ func = "missile", attr = "thunder", str = {type = "attack", pct = 100}, range = 320, check = 300, speed = 12, w = 24, h = 8, image = "bolt" }
-- 当たった所で小さく弾ける
local p_spark = shot{ ... }
p_shot:next{ p_spark }
p_spark:next{ skill_part("slash_kit#cut") }
fire(p_shot)
```
- 部品の変数は `p_部品名`（部品名が数字で始まっても、`shot` などの関数名と重ならないように）。`next2` などは `部品:next2{...}`。

## 試験
- 新規 `tests/editor_classic_skill_tree.gd`：55 成功、0 失敗（木・Lua・欄の入力と誤り・部品の追加/名前変え/消す/入口・別の技からの参照の直し・再生・技の追加・保存と開き直し）。
- `tests/editor_classic_skill.gd`：7/0（お知らせの確認を専用の欄の確認に変えた）。
- check_classic_skill 136/0、check_classic_missile 20/0、check_combat_skill_editor 10/0、check_authored_scenario_roundtrip 54/0。
- 技の制作画面を使う editor_*/check_* 64本：本線でも同じく失敗する5本（editor_cutscene_emission_shapes、editor_cutscene_particle_sprites、editor_lua_author_reference、editor_projectile_volley、editor_strategy_author_menus）のほかは合格。失敗の数も本線と同じ。
- C++ は変えていない（.so / .dll の作り直しなし）。

## 残したこと
- 再生は撃ち手と的が1体ずつ。部品ごとの絵（image）はまだ描かず、部品ごとの色の四角で出す。
- 段階4・6 の欄は保存だけ（戦闘ではまだ効かない）。
