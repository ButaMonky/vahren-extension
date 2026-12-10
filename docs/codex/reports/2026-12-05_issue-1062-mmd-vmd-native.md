# 報告：Issue #1062 MMD：VMD の補間を C++ へ

- 担当：Claude
- ブランチ：claude/mmd-vmd-native（claude/mmd-solver-native の上）

## したこと
- `native/mmd/mmd_motion_core.*`（Godot に頼らない普通の C++）：骨のキーと表情のキーの補間を書いた。
  - 前後のキーの探し方、次のキーが持つ曲線、ベジェの二分探索（24 回・1e-5）、まっすぐな曲線の見分け方。
  - どれも mmd_vmd.gd と同じ式。
- `MmdMotionNative`：VMD の骨と表情のキーを 1 回だけ渡し、毎コマ `apply_to(骨の計算)` で骨の計算（C++ 版）へ直接値を付ける。表情の重みは配列で返す。
- `mmd_model.apply_vmd`：骨の計算が C++ 版のときは、この補間を使う。同じ VMD なら作り直さない。それ以外はこれまでどおり。

## 試験
- `tests/mmd_solver_native.gd` に足した：骨と表情の値を、半端なフレーム（0.37 ずつ、範囲の外も）で GDScript 版と比べ、差は 0.0000000。
  - 箱人形と、手元の SIK☆（スイートマジック 185 本の骨・50 の表情）で確かめた。
  - 全体 7/7。
- `mmd_vmd` 23・`mmd_physics` 12 を、C++ 版・GDScript 版の両方で実行し、すべて成功。

## 速さ（SIK☆、1 コマ、この作業用の環境）
- 物理なし：GDScript 版 2.0 ms → C++ 版 0.41 ms（残りは表情の頂点の計算 約 0.3 ms）。
- 物理あり：4.2 ms → 2.9 ms（残りのほとんどは Bullet の物理）。
