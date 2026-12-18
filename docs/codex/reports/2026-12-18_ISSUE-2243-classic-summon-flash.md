# #2243 原作式の召喚：召喚の光・音・出る時と、弾からの召喚の上限

## 何が起きていたか（作者の実戦の指摘、2026-12-18）
- 召喚の技（賢者の石・サモンいんゆめくんなど、入口が func summon の技）で、効果音が鳴らず、召喚の演出（技の絵 s_fire が飛ぶ見た目）も出ない。
- 動かない大図書館1体で戦うと、原作では賢者の石が計3体（自分の summon_max 2 体＋正規兵で出た動員兵の1体）になるのに、Ex では2体（自分1＋動員兵1）。
- テスト戦闘で、賢者の石（add2 の6種からの選び）が毎回同じ種類になる。

## 原因
- `cast_classic` の召喚の道（`order_classic_summon`）は注文を作るだけで、技の音（EV_CLASSIC_SOUND）も絵も出さず、ユニットはその刻みの終わりにすぐ出ていた。
- 弾から出た召喚（正規兵の next3 → summon）を、呼び手の `classic_summons`（直接の召喚の上限 summon_max と比べる数）に数えていた。原作 0x54DF0D〜0x54DF2D の弾起点の召喚は軍の数（btl_unitmax）だけを見て、個人の上限は直接の召喚（0x57F20B）だけが見る（研究 REF_UNIT_EXP_SUMMON §15、REF_BATTLE_AI_MORALE の 0x57F190）。
- 編成画面のテスト戦闘は、乱数の種がいつも 12345（`scripts/main.gd`）。

## 直したこと
- 召喚の光（原作 SummonFlash、研究 REF_UNIT_EXP_SUMMON §14.1〜14.3）を `ClassicRunner` に足した（`spawn_summon_flash`・`step_summon_flash`、弾の `summon_phase`）。
  - 直接の召喚：呼び手の中心から着く所（今までの出る所）へ、20×20・不透明で、部品の speed（0 なら 8px/コマ）で飛ぶ。技の音・台詞・カットインはこの時に1回。
  - 弾から出た召喚：その弾が光になって、range が正ならその距離先、0 以下ならその場が着く所（range=−1 を 96 に置き換えない、§14.3）。
  - 着いたら部品の w・h・a に変え、time のコマでユニットが出る。光は time + anime × anime_interval のコマで消える（0x54F667〜0x54F6A6）。anime_interval を書かなければ 4。
- 注文（`ClassicSummonOrder`）に出す時 `due` を持たせ、刻みをまたいで残す（光が着くまで待つ）。数（上限・軍の数）は今までどおり発動の時に数える（原作は確保と配置の予約を発動の時にする、§14.1）。
- 弾から出た召喚は `classic_chain_summons` に数え、`classic_summons`（直接の上限）には入れない。呼び手が倒れたら呼んだユニットも倒れる決まりと、開幕動員の判定は両方を見る。
- 途中保存（版35の中に足す。作者方針で版は上げない）：弾の `summon_phase`、ユニットの `classic_chain_summons`、待っている注文、Lua 部品の `summon_anime_frames`。読み戻すときに注文の番号を確かめる。
- テスト戦闘は始めるたびに新しい種（`randi()`）。編成に `_seed` があればそれを使う。R のやり直しは同じ種。
- `docs/classic-adjustable-rules.md` に2行足した。

## 試験の期待を変えたもの
- `tests/check_opening_summon.gd`：開幕動員を個人の上限に数えない。直接の召喚が上限まで＋動員1人（作者の実機の確認：大図書館で計3体）。
- `tests/check_classic_chain_summon.gd`：個人の上限を明示しても、弾から出た召喚は止めない（以前は「旧作品の互換」で止めていた）。
- `native/core_tests/classic_battle_test.cpp`：召喚が光の後に出るので、出るまで刻みを進める。途中保存の数は保存した時の値と比べる。

## 確かめた範囲
- 新しい試験 `tests/check_issue_2243_classic_summon_flash.gd` 13 件合格（音・20×20 の光・着いた後の大きさ・遅れて出る・光が消える・待っている注文の途中保存と読み戻し）。
- 照合値の試験7本：check_determinism cb28a9fe94cc8b20・check_switch cff916ab0a8e1e91 など、すべて変化なし。
- 原作式の技の試験（summon・chain_summon・opening_summon・afterdeath・afterhit・cancel・lua・motion・wave・#2288）と召喚の試験（summon_*）、途中保存の試験：すべて合格。
- C++ 単体試験：13/14。残る1件（classic_battle_test の「check があれば目標の向こう側 32px」）は変更前から失敗している。
- 作者 PC の移植データ（迫真戦記の書き出し）で戦闘を回し、動かない大図書館1体で賢者の石が3体（種類も違う）出ることを確認（データはリポジトリに入れていない）。

## 残り
- 光の絵のコマ（anime）の数え直しは表示側（弾の年齢）のまま。着いた時に0へ戻す表示は未対応。
- 親が待ちの間に倒れた時、原作は確保済みの子をどう扱うか未確認（今は出さない）。
- 簡易戦闘の召喚（0x547490・0x553390）は別。
