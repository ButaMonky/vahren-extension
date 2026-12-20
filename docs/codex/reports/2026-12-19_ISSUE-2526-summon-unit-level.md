# #2526 召喚されたユニット・兵のレベルを覚える

## 変えたこと
- `scripts/battle_sim.gd`
  - `_unit_levels`：`_set_unit_growth` で強さを入れたときのレベルをユニットごとに覚える（隊長・兵・原作式の技で呼ばれたユニット）。
  - `_unit_level`：成長のある人材 → 覚えたレベル → 部隊の leader_level → 1 の順で返す。呼ばれたユニットがさらに呼ぶとき（連鎖の召喚）、孫のレベルが「子のレベル × summon_level %」になる。今までは子を 1 として計算していた。
  - 途中保存：呼ばれたユニットの分だけ `summon_levels` として足す（版は上げない。無い保存は今までどおり読む）。読み戻すときは 1〜9999 の整数で、ユニット番号が範囲内かを確かめる。読み戻しでは、今の表の呼ばれたユニットの分を消してから保存の分を入れる（地図切替つきの候補の経路も同じ）。
- 兵のレベルも覚えるので、兵が召喚の技を使ったときは兵のレベルが元になる（原作どおり。今までは 1）。

## 元
作者 PC の Dot の未保存の変更（`_classic_summon_spawn_levels`）を、兵も含む形にまとめ直した。

## 試験
- `check_classic_summon` 20/0（読み戻しの入れ替え、レベルを覚える・読み戻しで残る・保存の表の確かめを追加）
- `check_classic_chain_summon` 31/0、`check_issue_2243_classic_summon_flash` 22/0、`check_opening_summon` 失敗0、`check_classic_afterdeath` 14/0
- 照合値：check_determinism cb28a9fe94cc8b20、check_switch cff916ab0a8e1e91（不変）
