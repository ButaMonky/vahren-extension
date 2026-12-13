# 召喚 S4：状態「狙われない」（#1746）

仕様：docs/codex/tasks/BATTLE-SUMMON-SKILLS.md §3・§7（`untargetable`）・§12 S4。C++ は段階 SA（#1717）で入れ済み。

## 変えたこと
- `scripts/effect_data.gd`：状態の定義の `untargetable` を検査（真偽だけ。省略は false）。
- `scripts/battle_sim.gd`：
  - 戦闘の始めに「狙われない」状態の番号を覚える（`_setup_untargetable`）。C++ へは今の `add_effect_def` が欄をそのまま渡す。
  - `unit_untargetable(unit, viewer_team)`：その陣営から見て狙えないか。
  - `order_attack`：相手の隊長が狙われない部隊への攻撃の指示は受け付けない（記録にも残さない）。
  - 古い戦闘ライブラリ（`summon_units` が無い）では使わず、1回警告。
- `scripts/main.gd`：狙われない相手の上で右クリックしたら、攻撃の代わりに地面への移動にする。
- 試験 `tests/check_untargetable_status.gd`（30件）。

## 仕様に書いていない点の決め方（あとで変えやすい方）
- `untargetable` は `EFFECT_DEFAULTS` に**足さない**（仕様は「既定に false」）。「踏みとどまる」`endure` と同じ扱いにして、状態の画面で作った状態や書き出しに `untargetable: false` が増えないようにした。読み方は省略＝false なので動きは同じ。
- 攻撃の指示の判定は部隊の隊長で行う（C++ の部隊の狙いと同じ）。兵だけ狙われない場合は指示を受け付ける（兵は個別の狙いで外れる）。
- 狙っていた相手が途中で狙われなくなったとき、ほかに敵がいなければ CPU の部隊はその部隊の方へ動き続けるが、攻撃はしない（C++ の今の作り。直すには C++ を変えて dll を作り直す必要があるので、今回はそのまま）。
- 状態の画面の「狙われない」のチェックは S7。

## 確かめたこと
- 新しい試験 30/0。
- 照合値：check_strategy `9d4e0516a15f36f1`、check_determinism `cb28a9fe94cc8b20`（変化なし）。
- 回帰：補助の技・合図・召喚・巻き戻し・途中保存・対象選び・見本の試験、エディターの召喚の試験はすべて成功。
