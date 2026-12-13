# #1736 原作式の技のしくみの初心者向け解説

## 作ったもの
- `docs/classic-skill-guide.md`：技＝部品の木、原作の書き方（on/off・`attack*100`・親子の引き継ぎ `skill 子:親`・`@`）、自作の例「見本の矢」の分解、Ex の JSON と Lua の書き方、技を使うまでの流れ、欄123個の一覧と移植の印。
- 図3枚（`docs/classic-skill-guide/`）：部品の木と欄の仲間・見本の矢の分解・弾の出し方と動きの型。Python（PIL）で自作。

## 印の数え方
- 2026-12-13、ブランチ `claude/classic-yorozu`（PR #1732、#1673〜#1727 の上に積んだもの）の `classic_skill.gd` の `FIELDS` から数えた。
- ✅ 動く 79：C++ に渡す欄（`NATIVE_NUMBERS`・`NATIVE_BOOLS`・つなぎの一覧）と、GDScript で読む欄（func・attr・str・add・offset など）。ただし pair_next・just_next は読み込みだけでまだ出さないので 💾。
- 💾 保存だけ 34：主に絵の描き方（#1689）と、当たり方の knock・slow・attack_us など。
- ⬜ まだ 10：段階6の残り（special・wave・ray など）と far。

## 確かめたこと
- 文書だけの変更。コードは変えていない。
- 例の JSON は仕様書 §1 の形、Lua は `skill_hit_lua.gd` の `shot`・`:next`・`fire`・`skill_part` に合わせた。
