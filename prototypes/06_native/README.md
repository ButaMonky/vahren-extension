# 試作06 戦闘の計算を C++ に

試作05（部隊と大軍）の、重い戦闘の計算を C++ に移した試作。
画面・操作・地図の読み込みは GDScript のまま、毎刻み何百回も回る計算だけを C++ にした。

## 遊び方
- `遊ぶ.bat`：大きな平原で 549体（49部隊）
- `遊ぶ_大大軍2000体.bat`：同じ地図で 2193体（193部隊）。重さの確認用
- `遊ぶ_小さな戦い.bat`：試作04の地図で 8部隊
- 操作は試作05と同じ（左クリック/ドラッグで部隊を選ぶ、右クリックで移動・攻撃、[C] で青の CPU 切替 など）

## しくみ
```
GDScript（scripts/）                         C++（native/）
  main.gd・battle_view.gd・minimap.gd          godot/battle_native.*  … つなぎ役（GDExtension）
  battle_sim.gd …… 窓口 ─────呼ぶ──────▶      core/battle_core.*     … 計算の中心（Godot に頼らない）
                   ◀──配列で受け取る───
```
- `native/core/`：計算の中心。Godot のものを何も使わない普通の C++。将来エンジンを替えても持って行ける
- `native/godot/`：Godot とのつなぎ役。GDScript から `BattleNative` として使える
- `scripts/battle_sim.gd`：窓口。地図・兵種・部隊を C++ に渡し、毎刻みの後に位置・体力などを配列で受け取る
- 表示側は、ユニットの状態を番号で引く配列（`sim.pos[i]`・`sim.hp[i]` など）で読む
- `bin/`：組み立てた C++（`libbattle.windows.x86_64.dll` が PC 用、`.so` が作業用の環境用）
- `battle.gdextension`：Godot に「この .dll を読み込む」と教えるファイル

「同じ種なら同じ結果」を守るため
- 乱数は C++ の中の自前のもの（PCG32）だけを使う
- 浮動小数点の最適化（式の並べ替え・FMA の自動使用）を切って組み立てる（`native/SConstruct`）

## 速さ（128×80マス）
| | 試作05（GDScript） | 試作06（C++） |
|---|---|---|
| 計算 1刻み・549体（PC） | 22 ms | 0.36 ms |
| 計算 1刻み・2193体（PC） | ―― | 1.43 ms |
| 計算も動かしたときの FPS・549体（PC） | 23 FPS | 51 FPS |
| 計算も動かしたときの FPS・2193体（PC） | ―― | 27 FPS |
| 計算 1刻み・549体（作業用の環境） | 5.8 ms | 0.12 ms |

- PC（Windows）と作業用の環境（Linux）で、同じ戦いの結果が完全に一致した（`check_determinism.gd` の CHECKSUM が同じ）
- 今いちばん時間を使っているのは、GDScript で「描く物を集めて並べる」所（549体で 1フレーム約 8〜10 ms、2193体で約 20 ms・PC）。次に軽くするならここ

## C++ の組み立て方（作業用の Linux 環境）
`tools/build_native.sh prototypes/06_native`
（g++・mingw-w64・scons と、godot-cpp の 4.5 の版を使う。PC にコンパイラは要らない）

## テスト
- `tests/check_determinism.gd`：同じ種・同じ命令なら同じ結果か（`-- stage=small` で小さい戦い）
- `tests/bench_sim.gd`：計算の重さ（`-- stage=huge` で 2193体）
- `tests/bench_render.gd`：描画の重さ（画面あり）
