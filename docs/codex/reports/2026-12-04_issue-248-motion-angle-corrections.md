# #248 骨の角度に連動する画像補正

- 作業者 Codex
- 作業日 2026-12-04
- 作業枝 `codex/motion-angle-corrections`（元 `prototypes-02-09`）
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-motion-angle-corrections-248-dec04`
- 開始時のコミット `15de24c30939e27c3de45cf3fd1f4ae5ea334ff7`
- [作業範囲 #248](https://github.com/ButaMonky/vahren-extension/issues/248)

## 1. まとめ

「ボーン・動き」で、骨を基準姿勢から曲げた角度に応じて、画像全体または選んだメッシュ頂点を動かせる。角度ごとの横・縦のずれと補間を数値で指定し、再生位置をドラッグしながら補正前後を比べられる。保存作品を別のフォルダに移し、通常戦闘で袖口、本体メッシュ、手前・奥と武器の発射点を確認した。

## 2. 項目ごとの結果

| 項目 | 結果 |
|---|---|
| 入力角度と補間 | できた。基準から0・45・90度、範囲外、待機と歩行の混合、親だけを回した場合を確認。 |
| 画像・頂点 | できた。全体の移動、任意メッシュの選んだ頂点、同じパーツに重ねた二つの補正を確認。 |
| 編集 | できた。対象・角度・範囲を画面に表示。前後を同じ時刻で比較し、重複角度を拒否。Undo・Redo・キャンセルを確認。 |
| 保存・通常戦闘 | できた。移設した作品を再読込し、制作画面と通常戦闘の画素と、実発射の骨の位置を確認。 |

## 3. ファイル

| ファイル | 変更 |
|---|---|
| `prototypes/09_strategy/scripts/motion_rig.gd` | 局所回転から補正曲線を計算し、サンプルする絵と頂点に反映する。 |
| `prototypes/09_strategy/scripts/editor/motion_maker.gd` | 対象・骨・曲線・下見を編集する。編集の履歴と、参照中の骨の削除を扱う。 |
| `prototypes/09_strategy/scripts/editor/motion_rig_canvas.gd` | 選んだ頂点の番号を絵の上に表示する。 |
| `tests/check_motion_angle_corrections.gd`、`tests/editor_motion_angle_corrections.gd` | 骨・曲線の計算と、画面から通常戦闘までの試験。 |

## 4. 仕様の判断

- 任意の `angle_correction` をパーツまたはメッシュ頂点に保存する。値は入力の骨と、角度・二軸のずれ・補間を2〜16点。画像全体は px、頂点は画像の横幅・高さに対する割合。手前・奥の画像に同じ設定を使う。
- 基準姿勢との差を ±180° の局所角度として扱い、設定した範囲の外では端の値を使う。入力の度数を維持し、数値の往復変換で正負の端を取り違えないようにした。補間は直線と、始まり・終わり・両端を緩める設定。±180°をまたぐ動きを連続にしたいときは両側の値をそろえる。
- `MotionRig.correction_angle(degrees, rest_degrees)` は局所角度を基準との差にする。`angle_correction_problem(rule, bones, limit)` は入力の骨と曲線を検査する。`MotionRig.sample` の最後の引数で下見の補正の有無を切り替えられる。既存の呼び出しは補正済みを受け取る。

## 5. 試験

Windows、Godot 4.7.2、OpenGL 3、1920 × 1080。補正の実装前は専用計算試験の6項目が失敗した。差分、頂点、待機と歩行の混合、入力の検査で再現した。レビューで追加した試験は修正前19成功・1失敗。基準30°の局所210°を、制作画面と同じ正の180°として描くことを確認した。表は修正後の6本を試験用コピーで再実行した結果。

~~~powershell
./tools/run_tests.ps1 -Tests @('check_motion_angle_corrections','editor_motion_angle_corrections','editor_motion_mesh_topology','editor_motion_multipart_assets','check_motion_locomotion_pose','editor_projectile_muzzle')
~~~

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `check_motion_angle_corrections` | 20 | 0 |
| `editor_motion_angle_corrections` | 25 | 0 |
| `editor_motion_mesh_topology` | 44 | 0 |
| `editor_motion_multipart_assets` | 34 | 0 |
| `check_motion_locomotion_pose` | 32 | 0 |
| `editor_projectile_muzzle` | 25 | 0 |

範囲検査は基点 `15de24c` と比較し、OK 6件、NG 0件。

## 6. 画面で確かめる

1. 「ボーン・動き」で、画像パーツを選ぶ。「角度補正の対象」から「画像全体」または番号付きの頂点を選ぶ。
2. 「角度補正の曲線…」を開き、角度を読む骨、角度、横・縦のずれ、補間を設定する。
3. 「動き」で再生位置を前後へ動かし、「下見に角度補正を反映」を切り替える。右欄の角度とキャンバスの頂点番号で確認する。

コミット

- `Drive clothing and mesh offsets from local bone angles`
- `Keep authored degrees at the correction seam`
