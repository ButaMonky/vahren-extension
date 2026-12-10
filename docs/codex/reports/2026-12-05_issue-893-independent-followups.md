# 命中と射程切れに別々の設置技を割り当てる

[Issue #893](https://github.com/ButaMonky/vahren-extension/issues/893) の続き。作業枝は `codex/projectile-independent-followups`、起点は `eb72af19`、作業場所は `%TEMP%/vahren-vt-coverage-followup`。

- 追尾弾に「命中時の設置技」と「射程切れの設置技」を別々に指定する。遅れも個別に設定し、「派生の下見」でどちらを再生するか選べる。命中の例では、飛距離が短くても弾の届く位置に標的を置く。
- 状態の効果とLua、設置・命中粒子、戦闘の命中記録は、実際に出た設置技のものを使う。
- 独立した射程切れを使う戦闘だけ、戦闘の途中保存を版4にする。従来の作品と戦闘保存を引き続き開ける。Linux同梱版の更新は [#475](https://github.com/ButaMonky/vahren-extension/issues/475)。

![同じ追尾弾に別々の設置技と遅れを設定した画面](images/2026-12-05_issue-893-independent-followups.png)

## 確認

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080で両方を作成し、命中で派生する通常戦闘と移設・保存再開 | 36 | 0 |
| 射程切れが空の場所に起きる通常戦闘と移設・保存再開 | 36 | 0 |
| 射程切れの設置技が敵に当たり、設置粒子と命中粒子が出る通常戦闘 | 35 | 0 |
| 射程切れの条件・位置・刻みと、独立した設定の途中保存 | 29 | 0 |
| 従来の着弾経路、技の定義と通常出撃 | 33 | 0 |
| 本体・着弾・射程切れごとの命中時の効果とLua | 28 | 0 |
| 前のDLLが作った版3の戦闘保存を開いて32刻み進め、照合値と体力を比較 | 2 | 0 |

確認中に粒子設定の型と、C++への受け渡しの不足を修正した。戦略画面で出撃ボタンを押す確認が一度失敗し、再実行で同じ作品の出撃から保存再開まで確かめた。

```text
check_determinism cb28a9fe94cc8b20 失敗 0
check_switch cff916ab0a8e1e91 失敗 0
check_strategy dcedb91280542acf 失敗 0
check_climb 13ab8986ad71cb77 失敗 0
check_effects 82ce807572a4cf71 失敗 0
check_terrain_effects e98d8714e5bed192 失敗 0
check_move_types e451754a4e21329a 失敗 0
```

Windowsのビルドは `scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。終了行は `scons: done building targets.`。

## 手で確かめる方法

1. 戦略エディターの「技を作る」で、追尾弾と半径の違う「地面に残る技」を2つ作る。
2. 2つの設置技を命中時・射程切れに割り当て、遅れをそれぞれ指定する。「派生の下見」を切り替えて時間を動かす。
3. 追尾弾を人材に割り当て、通常出撃する。弾が消えた後、円が出るまでの間にF5で保存して開き直す。

飛行中の周期派生と、連射で特定時刻に標的が移動・消失する下見への派生表示は #893 に残る。

変更範囲検査 結果：OK 17 件、NG 0 件
