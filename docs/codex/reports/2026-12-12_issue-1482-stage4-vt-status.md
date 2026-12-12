# #1482 段階④ 状態異常の掛かり方

仕様 [BATTLE-VT-COMBAT.md](../tasks/BATTLE-VT-COMBAT.md) §3.2・§5（段階④の決めは §5 に書き直した）。作品の `rules.combat` が `"vt"` のときだけ。旧方式の命中時の効果・計算・乱数の回数・途中保存・照合値は不変。

作者の決定（2026-12-12）：掛かり方（判定）は原作どおり、掛かった後の効き目は Ex の今の効果（`effects.json`）を使う。各状態の効き目は新しく作り込まない。

## したこと
- 技の `add`（状態の一覧）・`add_per`（発動確率%、既定100）。`str`・`attr` と同じく技を当てた型へ写す。状態の名前は属性の一覧の ID・表示名・原作の名前（poi・para・sil・conf・ill・suck・magsuck）で書ける。
- 命中のたび：`add_per` の判定（1回）→ 状態ごとに、耐性 α＝10 は掛からない／α² の判定（即死以外）→ 量 ＝ 攻め側 dext × 修正値(α) × 乱数(damage_min2〜max2) − 受け側 dext × 乱数(status_guard_min〜max)。
- C++ のユニットに状態の値 `vt_status`（毒・麻痺・沈黙・混乱・幻覚・石化・恐怖の7つ、満タン 100）。量を引き、下限 −500、負の間は掛かっている。
- 吸血（体力を奪って足す）・魔吸（魔力を奪って足す）・即死（量 > 100 かつ 0〜10 の乱数 ≥ α で倒れる）。
- 効き目：毒の間は hprec なし、沈黙の間は mprec なし・魔力を使う技を撃てない、麻痺・石化の間は行動しない（ゲージを止める）。混乱・幻覚・恐怖は印だけ。
- 状態 → Ex の効果：`rules.vt.status_effects`（既定は 毒 → `poison` だけ）。負の間かけ続ける。効果の番号は GDScript が効果の登録の後に `_status_effect_index` として C++ へ渡す（`battle_sim.gd` の `_vt_native_rules`）。
- 属性の一覧に「恐怖 `fear`」を末尾に足した（今の番号は変わらない）。
- 途中保存：新方式の戦闘は版33で状態の値も書く（本線に入った原作式の技 #1493 が版32を使ったため、取り込みのときに33へずらした）。版32以前を読むと満タンで埋める。旧方式の戦闘は今の版・中身のまま。
- C++ に `get_vt_status()`（試験・表示用、ユニットごとに7つ）。
- 既存の試験1本の作り（目的は不変）：check_vt_mp の「途中保存の版 31」を「版 31 以上」にした（段階③の check_vt_action_speed と同じ扱い）。

## 決めたこと（解析に無い所の最小の決め。§5 に記載）
- 状態の値は「負の間は掛かっている」（解析が正。当初 §5 の「0 以下で掛かって値を戻す」はやめた）。
- 量の乱数：攻め側は原作の名前 `damage_min2`〜`damage_max2`（既定 0.5〜1.0）、受け側は当初 §5 の 0.25〜0.75（`status_guard_min`・`status_guard_max`）。
- 値の戻り方：刻みごとに 1秒あたり `status_recover`（既定 20）。麻痺・石化の間は行動の回が来ないので、行動の回ではなく時間で戻す。
- `add_per` の判定は1回の命中につき1回（状態ごとではない）。
- 掛けるのは直接の命中だけ（`HIT_SECONDARY`・味方・建物・倒れた相手には掛けない。旧方式の命中時の効果と同じ条件）。
- 即死は α² の判定を使わず、0〜10 の乱数 ≥ α の判定だけ（α＝10 は掛からない）。
- 近接の技は当てた後に魔力の消費を引く（今の順のまま）。魔吸で増えた魔力は、その後に消費が引かれる。

## ビルド
- Linux：`GODOT_CPP=/tmp/gcpp scons platform=linux target=template_release` → `scons: done building targets.`（3,033,984 バイト）
- Windows：同じに `platform=windows use_mingw=yes` → `scons: done building targets.`（2,571,264 バイト、依存は KERNEL32・msvcrt）。Windows 実機では未実行。
- 道具：g++ 13.3.0、MinGW-w64 g++ 13-posix、SCons 4.11.1、godot-cpp 27d9dd2。

## 試験（Linux・Godot 4.7.2 ヘッドレス）
| 試験 | 結果 |
|---|---|
| check_vt_status（追加） | 成功40・失敗0 |
| check_vt_mp | 成功25・失敗0（版の確かめを「31 以上」にした後） |
| check_vt_action_speed / check_vt_damage / check_vt_stat_names | 22・41・37 成功、失敗0 |
| check_effects / check_on_hit_status / check_remove_status / check_effect_period_lua_status | 22・12・32・24 成功、失敗0 |
| check_strategy | 成功（出力は基準と同じ） |
| 戦闘の関係する試験132本＋check_strategy＋check_vt_status（134本） | 129本成功。失敗5本は基準（段階③の .so と変更前の GDScript）でも同じ：check_ground_skill、check_battle_timeout、cover_battle_cases・terrain_world_cases（試験ではなく部品。SceneTree を継がない）、editor_authoring_scale_baseline（測定用。時間切れ） |
| 照合値 | 132本の出力を基準と比べ、違いは battle_sim.gd の行番号・実時間・試験ファイルの名前・辞書の並び・新方式の値（版32・属性の数）だけ。check_returning_tide_siege_endings の刻み数は基準でも 7〜8 で揺れる（回し直して確認） |
| C++ core_tests 5本 | 5本成功 |

check_vt_status の旧方式の固定値（段階③の .so で取った値、今回も同じ。技の add・add_per を渡しても同じ）：
- fight：`tick=150 winner=-1 hash=e867828f6d587cda`、途中保存 版1 md5 `35344351d6cbe2c8fbf073c333dad68c`
- heal：`tick=150 winner=-1 hash=b86e1e0ac1b40e4d`、途中保存 版1 md5 `acbc3fcd08e9106edaf95713a8654e4e`

## 残り
- 混乱・幻覚・恐怖の動き（今は印だけ）。作者が効き目を作るときに `rules.vt.status_effects` で Ex の効果に結ぶか、動きを足す。
- `drain`（ドレイン）は扱っていない（原作での意味を確かめてから）。
- 戦闘画面の状態の表示（`get_vt_status()` で読める。Ex の効果に結んだ状態は今の効果の表示に出る）。
- 状態の値の戻りの速さ（20/秒）・量の乱数の範囲は仮。作者が迫真戦記と見比べて `rules.vt` で直す。
- 制作画面で add・add_per を編集する欄（段階⑤）。
- 版31の途中保存を読んだときは、新方式の表が入った計算へ読む場合に満タンで埋める（表の無い空の計算へ読むと 0 から始まり、時間で満タンへ戻る。0 は負ではないので掛かってはいない。段階③の魔力と同じ扱い）。版31の新方式の途中保存は手元の枝だけで、配られていないので試験していない。
