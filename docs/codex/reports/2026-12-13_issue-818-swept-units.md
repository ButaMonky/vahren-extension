# #818 鉄砲水：流されている間は自分で歩けない／歩きが弱まる

担当 Claude（architect）。ブランチ `claude-duet/818-swept-units`、起点 `origin/prototypes-02-09` cf116361。

## 何が起きていたか
当たり判定（hazard）の押し流しは、毎刻みの最後（ユニットの歩きと押し合いの後）に `push × 刻みの秒数` だけ動かすだけだった。ユニットは同じ刻みで自分の隊形の場所へ普通の速さで歩くので、押す力と自分の歩きが打ち消し合い、押し終わるとすぐ歩いて戻っていた。

## 足したもの（当たり判定の欄。無ければ今まで通り）
| 欄 | 値 | 意味 |
|---|---|---|
| `sweep` | `"none"`（既定）・`"weaken"`・`"carry"` | 当たり判定の中にいる間の自分の歩き。知らない値は `"none"` |
| `walk_scale` | 0〜1、既定 0.3 | `weaken` のとき、自分の歩きの速さに掛ける倍率 |

- `none`：今まで通り（押されながら歩ける）。
- `weaken`：中にいる間、歩きの速さが `walk_scale` 倍。
- `carry`：中にいる間は自分で歩かない（押す力だけで動く。止まることもできない）。
- 効くのは、その当たり判定が今そのユニットに当たっているとき（時刻・飛んでいるか `hit_fly`・形が同じ判定）。押す向きが 0 の当たり判定でも効く（「まだ水の中」を表せる）。
- 複数の当たり判定が重なったら一番弱い値（carry が最優先）。並び順に左右されない。
- 止めるのは「歩き」（`move_to`）だけ。技の踏み込み・原作式の slide などは変えない。

例：
```json
{"type": "hazard", "t0": 1.0, "t1": 2.0, "shape": "rect", "rect": [[0, 2], [39, 2]], "dps": 0,
 "push": [6, 0], "sweep": "carry"}
```

## 変えたファイル
- `native/core/battle_core.h`・`battle_core.cpp`：`Hazard::sweep`・`walk_scale`、当たっているかの判定を `hazard_hits` にまとめ（計算は同じ）、`swept_walk_scale` を `move_to` で掛ける。ユニットの処理順は変えない。
- `native/core/battle_checkpoint.cpp`：版35の欄として `sweep`・`walk_scale` を足す（版は上げない。#1482 の方針）。`none` 以外の当たり判定がある戦闘は版35で書く（無い戦闘は今まで通りの版）。読むときに知らない値を断る検査を足した。
- `native/godot/battle_native.cpp`：`add_hazard` の辞書から `sweep`・`walk_scale` を読む。
- `scripts/gimmick_runner.gd`：ギミックの当たり判定の欄を C++ へ渡す。
- `scripts/editor/gimmick_schema.gd`：当たり判定の欄に「中にいる間の歩き（流され方）」の選択（`sweep_modes`）と倍率を足す。
- `scripts/editor/tool_gimmick.gd`：数の欄が無いときの表示に `default` を使う（倍率の欄が無い当たり判定で 0 ではなく 0.3 を出す。1行）。
- 試験：`native/core_tests/hazard_sweep_test.cpp`、`tests/check_issue_818_swept_units.gd`。
- `bin/libbattle.linux.x86_64.so`・`bin/libbattle.windows.x86_64.dll` を作り直した。

## 試験
- `hazard_sweep_test`：14 件すべて合格。兵が右へ 6 マス/秒で 1 秒押され、続く 2 秒は押さない水の中にいる場合：
  - none：押された 4.000 マス、戻った 3.817 マス（作り直す前の .so でも同じ値）
  - carry：押された 6.000 マス、戻った 0.000 マス
  - weaken（0.3 倍）：押された 5.375 マス、戻った 1.500 マス
  - weaken 0 倍＝carry、1 倍＝none と同じ。途中保存の写し→当たり判定の無い計算へ戻しても流され方・倍率が戻り続きが同じ。知らない値は読まない。
- `tests/check_issue_818_swept_units.gd`：成功 16、失敗 0（欄が無い＝none と同じ、知らない値＝none、carry は戻らない、weaken は遅く戻る、walk_scale 0.6 はもっと速く戻る、F5 の保存・戻しで続きが同じで歩き出さない、C++ の途中保存に入る、エディターの欄と選択肢）。
- 他の core_tests 11 本すべて合格。
- 照合値：`check_strategy` hash=9d4e0516a15f36f1、`check_determinism` CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（変わらない）。
- 当たり判定・ギミック・途中保存・巻き戻し・返し潮などの画面なし試験 74 本：69 本合格。不合格 5 本（check_battle_timeout・check_gimmick_cutscene_order の読み込みエラー、check_ground_skill、check_returning_tide_f5、check_returning_tide_portable_f5）は既知の不合格。
- エディターのギミック試験 14 本（xvfb）：13 本合格。editor_gimmick_particle_scrub の1件（作業ファイルを開き直す）は基準のブランチでも同じく失敗。

## 組み立て
`native` で（godot-cpp 4.5 枝 27d9dd2、SCons 4.11.1、MinGW-w64 GCC 13-win32）：
```
GODOT_CPP=/home/claude/godot-cpp scons platform=linux target=template_release build_profile=../../../tools/godot_cpp_build_profile.json
GODOT_CPP=/home/claude/godot-cpp scons platform=windows use_mingw=yes target=template_release build_profile=../../../tools/godot_cpp_build_profile.json
```
どちらも `Linking Shared Library ... scons: done building targets.` で終わった。SConstruct・third_party は変えていない。

## 残り・注意
- 押す力が無くなった後（当たり判定の外へ出た後・終わった後）は、今まで通り隊形の場所へ歩いて戻る。戻らせたくない間は、押さない当たり判定を `carry` で続けて置く（試験と同じ形）。
- 古い版35の途中保存（原作式の技を使った戦闘）は読めなくなる（#1482 の方針どおり）。
- 作者の Windows での起動確認は未実施。
