# #817 鉄砲水：川に沿って進む濁流の前線（当たり判定の形「流れ」）

担当 Claude（architect）。ブランチ `claude-duet/817-flow-front`（#818 のコミット 61a7186a の上に積む）。

## 何ができるようになったか
当たり判定に新しい形 `"shape": "flow"`（流れ）を足した。川をなぞった道筋を前線が上流から下流へ進み、前線が通った所だけが当たり、その場所の道筋の向きに押す。今までの四角・円は何も変えていない。

| 欄 | 既定 | 意味 |
|---|---|---|
| `shape` | `"rect"` | `"flow"` で流れ |
| `path` | なし | 道筋の点 `[[横, 縦], ...]`（マスの番号。マスの中心を通る。2点以上） |
| `front_speed` | 0 | 前線の速さ（マス/秒）。`t0` に最初の点を出る。0 以下なら道筋全体が最初から当たる |
| `width` | 1 | 流れの幅（マス）。道筋から幅の半分以内に当たる（道筋の両端は丸く広がる） |
| `strength` | 0 | 押し流す強さ（マス/秒）。向きはいちばん近い区間の向き |
| `tail` | 0 | 前線が通ってから当たる秒数。0 なら `t1` まで当たり続ける |
| `t0`・`t1`・`dps`・`hit_fly` | 今まで通り | 流れでもそのまま効く |
| `sweep`・`walk_scale` | #818 | 流れの中の歩き（none・weaken・carry）もそのまま効く |

- 流れでは `push`（決まった向き）は使わない。
- 押す向き：ユニットにいちばん近い道筋の点を、前線が通った範囲の中だけで探し、その区間の向き×`strength` で押す。同じ距離なら後の区間を使う（曲がり角の外側では次の区間へ曲がって流れる）。
- 計算はマス単位だけ（画面のピクセルを使わない）。区間は道筋の順、ユニットは番号の順に調べる。
- 流れは景観物（壊れる物）には当てない（今まで通り四角・円だけ）。

例（試験と同じ L 字の川）：
```json
{"type": "hazard", "shape": "flow", "t0": 1.0, "t1": 21.0, "dps": 0,
 "path": [[2, 5], [20, 5], [20, 25]], "front_speed": 4, "width": 3, "strength": 3, "sweep": "carry"}
```

## エディター
- 当たり判定の設定に「形」（四角・流れ・円）を足した。流れにすると、道筋・前線の速さ・幅・強さ・tail の欄に切り替わる（四角の範囲と押す向きの欄は隠す）。
- 道筋は「横,縦」を空白で区切って書くか、「地図で点を足す」を押して地図をクリックで足す（右クリックでやめる）。「全部消す」もある。
- 地図に道筋の線を描き、下見の再生中は前線の位置を幅の円で描く。
- 道筋を地図の上でドラッグして直す道具は作っていない（点の書き直しは文字の欄で行う）。

## 変えたファイル
- `native/core/battle_core.h`・`battle_core.cpp`：`Hazard` に `path`・`front_speed`・`width`・`strength`・`tail`、形の番号 `HAZARD_FLOW`。`flow_contains`（前線の範囲といちばん近い区間）を足し、`hazard_hits` で使う。押す処理は流れだけ区間の向きで押す。
- `native/core/battle_checkpoint.cpp`：版35の欄に流れの欄を足す（版は上げない）。流れがある戦闘は版35で書く。形の番号と数が壊れていないかを読むときに調べる。
- `native/godot/battle_native.cpp`：`add_hazard` が `"flow"` と流れの欄を読む。
- `scripts/gimmick_runner.gd`：流れの欄を C++ へ渡す（道筋の点をマスの中心に直す）。流れは景観物へ渡さない。
- `scripts/editor/gimmick_schema.gd`：形・流れの欄、選択肢 `hazard_shapes`、道筋の文字との変換、前線の位置の計算（下見用）。
- `scripts/editor/tool_gimmick.gd`：形で出す欄を切り替える、道筋の欄（points）、地図のクリックで点を足す、道筋と前線を描く。当たり判定の選択欄にも名前を付けた（試験から探すため）。
- 試験：`native/core_tests/hazard_flow_test.cpp`、`tests/check_issue_817_flow_front.gd`、`tests/editor_issue_817_flow_path.gd`。
- `bin/libbattle.linux.x86_64.so`・`bin/libbattle.windows.x86_64.dll` を作り直した。

## 試験
- `hazard_flow_test`：14 件すべて合格（始まる前は当たらない、前線より先は押されない、通った所は区間の向きに押される、角で向きを変える、幅の外は押されない、tail で取り残される、前線の速さ 0、carry との組み合わせ、同じ準備なら同じ位置、途中保存の往復、壊れた道筋は読まない）。
- `tests/check_issue_817_flow_front.gd`：成功 17、失敗 0（曲がった道筋に沿う前線・押す向き、流れ＋carry で兵が歩いて戻らない（none 2.000 マス、carry 5.400 マス）、F5 の保存・戻しで続きが同じ、C++ の途中保存に入る、四角の当たり判定は #818 の前と同じ 4.000・3.817 マス、エディターの欄・選択肢・道筋の文字の変換・下見の前線の位置）。
- `tests/editor_issue_817_flow_path.gd`（xvfb）：成功 8、失敗 0。
- `tests/check_issue_818_swept_units.gd`：成功 16、失敗 0。core_tests 13 本すべて合格。
- 照合値：`check_strategy` hash=9d4e0516a15f36f1、`check_determinism` CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（変わらない）。
- 画面なし試験 78 本：73 本合格。不合格 5 本は既知（check_battle_timeout・check_gimmick_cutscene_order の読み込みエラー、check_ground_skill、check_returning_tide_f5、check_returning_tide_portable_f5）。
- エディターのギミック試験 15 本：14 本合格。editor_gimmick_particle_scrub の1件は基準のブランチでも同じく失敗。

## 組み立て
#818 と同じコマンド（godot-cpp 4.5 枝 27d9dd2、SCons 4.11.1、MinGW-w64 GCC 13-win32、`build_profile=tools/godot_cpp_build_profile.json`）。どちらも `scons: done building targets.` で終わった。SConstruct・third_party は変えていない。

## 残り・注意
- 道筋を地図の上で動かして直す道具は無い（文字の欄で直す）。
- 道筋の向きが急に変わる角では、角の外側で次の区間の向きに切り替わる（向きをなめらかに混ぜることはしない）。
- 流れは景観物を壊さない。必要なら別に四角の当たり判定を重ねる。
- 古い版35の途中保存（原作式の技を使った戦闘）は読めなくなる（#1482 の方針どおり）。
- 作者の Windows での起動確認は未実施。
