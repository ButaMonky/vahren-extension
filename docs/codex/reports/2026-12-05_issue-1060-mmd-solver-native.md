# 報告：Issue #1060 MMD の骨の計算を C++ へ

- 担当：Claude
- ブランチ：claude/mmd-solver-native（claude/mmd-physics の上）

## したこと
- `native/mmd/mmd_solver_core.*`（Godot に頼らない普通の C++）：骨の計算を GDScript 版と同じ手順で書いた。
  - 変形の順、付与（ローカル・連鎖・IK・負の割合）、軸固定。
  - IK（CCD、ひざのような 1 軸の面、角度の制限、いちばん近かった時へ戻す）。
  - 骨の表情（グループの中も）、物理の前後の 2 段。
- `native/mmd/mmd_math.h`：Godot の Vector3・Quaternion・Basis・Transform3D と同じ式の小さな数学。
  - 正規化で逆数を掛けるところまで Godot の手順を写した。
  - IK は少しの差が積み重なると答えがずれるため、こうした。
- `native/mmd/mmd_rig_core.*`：剛体と骨の受け渡し（mmd_physics.gd の target・step・write_bones と同じ式）も C++ の中で行う。
- `MmdSolverNative`（Godot へのつなぎ役）と `MmdPhysicsNative.bind_rig／step_with_solver`。物理の .dll（libmmd_physics）に一緒に入れた。
- `mmd_bone_solver.gd`：C++ 版があればそちらで計算する。
  - `local_xf`・`global_xf` は、読まれた時だけ C++ 版から写す。
  - `write_to` も C++ 版で書く。
  - 骨の設定を書き換えた時は `reload_model()` を呼ぶ。
  - `find_bone` を名前の表で引くようにした（これまでは毎回、全部の骨を順に比べていた）。
  - GDScript の計算は残した。C++ 版が無いときと、試験で答えを比べるときに使う。

## 試験
- `tests/mmd_solver_native.gd`（新規）6/6。
  - 乱数のいろいろな姿勢・表情・IK の入り切り（40 通り）で、両方の版の差は 0.000000。
  - モーションを流しても同じ。物理と一緒でも同じ揺れ。
  - `MMD_MODEL`・`MMD_MOTION` で手元のモデルとモーションでも比べられる。
  - 手元の SIK☆（骨 169 本）でダンス 601 コマを比べても差は 0.000000。
- `mmd_bone_solver` 26、`mmd_vmd` 23、`mmd_physics` 12 を、C++ 版・GDScript 版（`MMD_NATIVE=0`）の両方で実行し、すべて成功。`mmd_loader` 33、`mmd_toon` 9 も成功。

## 速さ（SIK☆、この作業用の環境）
- 骨の計算：GDScript 版 0.74 ms → C++ 版 0.035 ms（約 21 倍）。
- 1 コマ全体（VMD を読む＋表情＋骨＋物理）はまだ約 4.5 ms。いまの内訳は次のとおり。
  - VMD のキーの補間（GDScript）：約 2.5 ms。
  - Bullet の物理：止まっているとき 1.2 ms、踊っているとき約 3 ms。

## まだのこと
- VMD のキーの補間（ベジェ曲線）も C++ に移す（次の候補）。
