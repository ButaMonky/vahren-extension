# PNG の四隅を骨に結ぶ

## 1. まとめ

「ボーン・動き」で画像の四隅を個別に動かし、選んだ骨に結べる。固定した辺を残したまま旗の先を伸ばすような動きを作れる。骨で使っているイージングが、そのまま四隅の動きに反映する。保存した動きを戦略イベントの立ち絵や通常戦闘のユニットに割り当てて再利用できる。

| 場所 | できること |
| --- | --- |
| ボーン編集 | 角を選び、ドラッグまたは百分率で位置を調整し、骨を選ぶ。操作単位で元に戻せる |
| 動きの下見 | 手前・奥を切り替え、時間を前後に動かして形を見る。右端まで動かすと最後のキーを表示する |
| 戦略イベント | 角の変形、表情の画像、立ち絵の不透明度と重ね順、カメラを同じ時点で描く |
| 通常戦闘 | 手前・奥のPNGを使用する。変形後も他の部品との重ね順と、地形の後ろにいるときの影絵が効く |

## 2. 決めたこと

- 左上・右上・右下・左下の各角は、画像の幅と高さに対する割合で調整する。手前と奥のPNGの寸法が違っても同じ割合を使う。
- 骨は1つの角に1本。角の位置は基準姿勢からの骨の動きに追従する。左上から右下への対角線で分けた2枚の三角形で描く。
- 戦闘では、変形する画像だけ2枚分を既存の一括描画へ送る。角を調整していない画像は従来の四角1枚で描く。
- Linux用の組み立てと実戦描画は未確認。対応ライブラリがない環境では、通常戦闘でその画像を従来の四角として描く。ボーン編集と戦略演出はGDScriptで変形できる。
- 1つの角に複数の骨を混ぜる、画像を任意の位置で細かく分割する、といった編集は別に必要。

## 3. 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 四隅の計算・保存 | 16 | 0 |
| ボーン編集の実画面 | 16 | 0 |
| 戦略イベントの実画面 | 7 | 0 |
| 通常戦闘での画像・イージング・重ね順・奥行きの実画素 | 9 | 0 |
| 既存の動き・ボーン編集・イージング・追尾弾 | 72 | 0 |

通常戦闘試験の初回は、イーズインの境界より外の点を試験が拾っていた。実装は変えず、既存の3乗のイージングから中間時点で絵があるはずの点を計算した。元の矩形では色がなく、イーズインでは色が出る点と、線形補間なら色が出るがイーズインでは届かない点の両方を調べた。

| 既存の照合 | 値 |
| --- | --- |
| `check_determinism` | `cb28a9fe94cc8b20` |
| `check_switch` | `cff916ab0a8e1e91` |
| `check_strategy` | `dcedb91280542acf` |
| `check_climb` | `13ab8986ad71cb77` |
| `check_effects` | `82ce807572a4cf71` |
| `check_terrain_effects` | `e98d8714e5bed192` |
| `check_move_types` | `e451754a4e21329a` |

## 4. 確かめ方

1. 「ボーン・動き」でPNGの部品を選び、「四隅を変形」を有効にする。
2. 角を選び、画面でドラッグするか数値を入力し、追わせる骨を選ぶ。
3. 骨にイージングを付け、再生位置を動かす。保存した動きを立ち絵や隊長に割り当てる。

![四隅のピンを調整する画面](images/four-corner-studio.png)

![戦略イベントで角が動く立ち絵](images/four-corner-cutscene.png)

![通常戦闘で別々の手前・奥PNGを変形した試験の旗](images/four-corner-battle.png)

## 5. 主な変更

`MotionRig.corner_positions()` が画像の4点を返す。ボーン編集と戦略演出は `MotionRigArt.draw_part()` を共用する。戦闘は `rig_battle_view.gd` を経て、C++ と `sprite_batch.gdshader` の既存の一括描画と奥行き判定を使う。4本の新しい試験を追加した。

開始コミット `dab23f6`。作業場所 `%TEMP%/vahren-authoring-roundtrip-dec03`。Windowsの組み立ては GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

```text
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `<godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

変更範囲の検査 OK 18 件、NG 0 件。

```text
906a065 PNGの四隅を骨に結んで演出と通常戦闘で使う
```
