# 報告：Issue #1039 MMD の段8：物理（髪・スカートの揺れ）

- 担当：Claude
- ブランチ：claude/mmd-physics（claude/mmd-toon の上）

## したこと
- 作者の決定（12/4）どおり、物理は **Bullet 3.25**（zlib ライセンス）を C++ で直接使う。
  - `native/third_party/bullet/`：LinearMath・BulletCollision・BulletDynamics だけを入れた。
  - 戦闘の .dll とは別の小さな GDExtension（`mmd_physics.gdextension`、`bin/libmmd_physics.*`）。戦闘の .dll を作り直さないので、他の作業とぶつからない。
  - 組み立て：`scons platform=windows target=template_release use_mingw=yes mmd=yes`（`mmd=yes` で物理の .dll だけを作る）。
- `native/mmd/mmd_physics_core.*`：Godot に頼らない中心の部分。
  - 剛体（球・箱・カプセル）。骨追従は「物理で動かない剛体」として扱う。
  - ジョイントは 6 自由度＋ばね（MMD と同じ btGeneric6DofSpringConstraint）。
  - 重力 98、床（高さ 0）、衝突グループ。
  - 1/120 秒ずつ自前で進める。同じ dt の並びなら同じ結果になる。
  - 骨追従の剛体は、1 コマのあいだに前の姿勢から次の姿勢へ少しずつ動かす。急に飛ぶと周りの髪やスカートを強くはじいてしまうため。
- `native/mmd/mmd_physics_native.*`：Godot へのつなぎ役 `MmdPhysicsNative`。
- `scripts/strategy/mmd/mmd_physics.gd`（新規）：PMX の剛体とジョイントから物理を組み立て、剛体と骨の間で姿勢を受け渡す。
  - 剛体の 3 種類（骨追従／物理／物理＋骨位置合わせ）を MMD と同じに扱う。
  - オイラー角は Y・X・Z の順に掛ける。
- `mmd_bone_solver.gd`：計算の順を「物理の前の骨 → 物理 → 物理で動く骨と、その子の骨 → 物理の後の骨」にした。
- `mmd_model.gd`：次を足した。
  - `enable_physics()`／`disable_physics()`／`reset_physics(settle)`（巻き戻したときやポーズを変えたとき）。
  - `update_pose(dt)`、`apply_vmd(vmd, frame, dt)`。
  - VPD を当てたときは、自動で物理を置き直す。
- 試験用の `box_doll_hair.pmx`（自作の箱人形に髪の房 3 本と、物理の後で動く先端を足した物）。既存の `box_doll.pmx` は 1 バイトも変わらない。
- `tests/mmd_physics.gd`（新規、画面なし）12/12。
  - なびく・戻る。
  - 骨の長さが保たれる。
  - 物理の後の骨が付いていく。
  - 倒れても重さで垂れる。
  - 同じ動かし方なら同じ結果。
  - 巻き戻せる。
  - 物理を切れる。
- 既存の MMD の試験：読み込み 33、骨 26、VMD 23、描き方 9（すべて成功）。

## 確かめたこと
- 手元の SIK☆（リポジトリには入れない）で確かめた。剛体 94（骨追従 26・物理＋骨位置合わせ 68）、ジョイント 138。
  - ダンスの VMD で、スカートが回ると広がり、ポニーテールがなびくのを画像で確かめた。
  - 骨と物理を合わせて 1 コマ約 9 ms（GDScript の骨の計算が大半）。

## まだのこと
- 骨の計算そのものを C++ に移す（速さ）。
- 演出のタイムラインで時刻を飛ばしたときの扱い。今は `reset_physics` で置き直す。前もって計算して覚えておく方式は、段7（エディターへのつなぎ込み）で考える。
- SIK☆ のダンスで、目が白く見える場面がある。表情「こっちみんな」のときに瞳が白目の後ろへ下がるためと見ている。物理とは別に調べる。
