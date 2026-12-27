# #1112 人材に複数の攻撃の技を持たせる（報告）

## 原作の決め方（研究リポジトリ REF_SIMPLE_BATTLE_ENGINE §5.1、静的解析）
- ユニットの技の一覧（Unit +0x18650、作った順）を先頭から見て、使える最初の1つだけを使う。
- 原作式の技どうしの複数持ちは #1797（classic_alternates・部隊の leader_classic_more・兵種の classic_skills）で入っている。
  今回は、人材が複数の技を持つ道（戦略のデータ・セーブ・章の Lua・次の出撃）と、新方式の技どうしの複数持ち（C++）を足した。

## 作ったもの
- 人材の欄 `battle_extra_skills`：1つ目の技 `battle_skill` の後に使う順で並べた技IDの配列（7件まで）。
  重なり・1つ目と同じ技・常に効く技・回復と補助の技は入れない（回復と補助は別の決まりで選ぶため）。
- C++：`UnitType::skill_alternates`（新方式の技）と `set_unit_type_skill_alternates`。攻撃するときは
  自分の技 → 一覧の順に、届く・待ちが明けた・魔力が足りる・召喚の上限に届いていない・作者の条件（Lua）が許す、を見て
  最初の技を使う。届く技が1つでもあれば立ち止まり、敵を探す距離もいちばん遠くまで届く技で決める。途中保存の形は変えない
  （型の設定は準備で作り直す。戻したときは今の値を残す）。
- 戦闘（battle_sim.gd）：部隊の欄 `leader_extra_skills`（SquadAuthoring.apply_person が作る）から、
  1つ目が原作式なら原作式の技を #1797 の一覧へ、新方式（または兵種の既定の攻撃）なら新方式の技を新しい一覧へ渡す。
  方式の違う技は使わずに1回警告する。新方式の技の着弾後の続きの絞り込みは `_deployed_followup` にまとめて、1つ目の技と同じ決め方にした。
- 章の Lua：`learn_person_skill(id, skill)`・`forget_person_skill(id, skill)`（章の変更）、`person_has_skill(id, skill)`（条件）。
  同じ区間の誤りでほかの変更も取り消す決まりは今までどおり。昇格（`set_person_combat_form`）で1つ目にした技は、ほかの技から外す。
- セーブ：欄を足すだけ（版は上げない）。読み込みで作品から消えた技などを外して警告する。
- 技エディター：「ほかの技として足す」ボタン、「割り当てを外す」で選んでいるほかの技を外す、下の欄に「ほかの技（この順に使う）」。
- 作品の検査：`battle_extra_skills` の誤りを知らせる。

## 決めたこと（変えやすい方を選んだ。#1482 にも記録）
- 欄は `battle_skill` を配列に替えず、`battle_extra_skills` を足した（今までの作品・セーブ・Lua はそのまま読める）。
- 原作式と新方式は混ぜない（C++ の選び方が別の道のため）。混ぜた分は戦闘で警告して飛ばす。
- 件数は 7（1つ目と合わせて 8。CLASSIC-SKILL §2.14 の「8 個まで」に合わせた）。
- `forget_person_skill` はほかの技だけを外す。1つ目は `set_person_combat_form` で替える。

## 見つけたこと
- 章の Lua へ「表の中の表の中の表」（例：引数の表 → 人材ごとの表 → 技ごとの真偽）を渡すと、Godot の終わりに
  `free(): invalid size` で落ちる（LuaAPI の受け渡し）。技の持ち方は「人材ID\t技ID」をキーにした1段の表にした。

## 試験
- C++：`native/core_tests/skill_alternates_test.cpp`（20件）。`bash core_tests/run_all.sh` は 成功36・失敗1
  （classic_battle_test の召喚の位置の1件は、変更前の本線でも同じく失敗する）。
- GDScript：新規 `tests/check_person_extra_skills.gd`（34件）、`tests/editor_person_extra_skills.gd`（実際のクリック、9件）。
- 関係する既存の試験 24 本（照合値つき7本 check_determinism・check_switch・check_strategy・check_climb・check_effects・
  check_terrain_effects・check_move_types を含む）がすべて合格（Linux、Godot 4.7.2）。
- 組み立て：`scons platform=linux target=template_release`・`scons platform=windows use_mingw=yes target=template_release`
  （godot-cpp 4.5、build_profile は tools/godot_cpp_build_profile.json）。Windows での起動確認はまだ。

## まだのこと
- 人材の写し（人材を呼ぶ技）には、ほかの技を付けていない（写しは1つ目の技と常に効く技だけ）。
- 技の Lua の `person_get` からほかの技は読めない（章の Lua の `person_has_skill` だけ）。
- 戦略画面の人材の情報の窓には、ほかの技をまだ出していない（技エディターの下の欄だけ）。
