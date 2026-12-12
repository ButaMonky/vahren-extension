# #1468 巻き戻しの部品 段階A（C++）報告

- ブランチ：claude/project-thread-3c1jb4、仕様：docs/codex/tasks/BATTLE-REWIND-PARTS.md §8 A-1〜3
- 足したもの
  - `Unit::skill_sealed`：封じられた人は技（通常攻撃を含む）を出せない。歩くことはできる。途中保存には書かない（版 29 のまま。巻き戻し・読み込みの後は段階 D の GDScript が入れ直す）。
  - `set_unit_skill_sealed(id, bool)`、`adjust_hp(id, 量)`（刻みの外で体力を増減。0 以下で刻みの中と同じ後始末で倒れる。隊長交代・全滅・勝敗は次の刻み）。
  - Godot から `set_unit_skill_sealed` / `adjust_unit_hp`。
- 試験：C++ skill_seal_hp_test 37 項目、既存の C++ 試験すべて成功。封印を使わない戦闘は種 1・7・12345 で照合値と途中保存のバイト列が変更前と一致。Godot 試験 check_strategy（9d4e0516a15f36f1）・check_battle_checkpoint 26・check_ally_heal 11・check_friendly_fire_skill 24・check_battle_rewind 80・check_ally_buff_skill 31・check_growth_battle 11 すべて成功。
- 独立レビュー：承認。注意 2 点（倒れない増減では表示への知らせを出さないので段階 D で表示の更新を確かめる／封印は通常攻撃も止めることをヘルプ文に書く）。
- 仕様とのずれ：補助の技は封印を外してから最大 retarget_interval_ticks 待つことがある。封じられた刻みに予約された技は捨てられる。
- 残り：作者の Windows での起動確認（.dll を Linux 上の MinGW で作り直した）。段階 B〜E。
