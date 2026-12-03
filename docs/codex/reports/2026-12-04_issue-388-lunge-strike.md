# #388 地上で踏み込む近接技

[Issue #388](https://github.com/ButaMonky/vahren-extension/issues/388)
基点 `a7ac9f02c9b007b60d9f16da5ff422628eb6ec7d`
作業場 `C:/Users/Saito/AppData/Local/Temp/vahren-lunge-strike-388-dec04`

## まとめ

| 項目 | 結果 |
| --- | --- |
| 技を作る | 槍突きの「地上で踏み込む」で距離・開始・終了を指定。平地の下見を前後に動かすと使用者の位置と命中時間帯が切り替わる |
| 適用と保存 | 作品を保存して開き直し、人材から技が通常戦闘へ渡ることを確認 |
| 通常戦闘 | 最初に決めた方向に進み、固定位置に同じ敵が残っていれば従来の範囲・近接射程で命中する |
| 障害と中止 | 壁、登れない段、足場のないマス、敵の門、斜めの角で止まる。途中で敵が動けば追尾せず、敵か使用者が倒れたときと戦場切替後は旧発動が残らない |

## 判断と制限

- 設定は固定点の近接技だけに追加した。距離は0〜3マス。時間は0.01秒刻みで入力し、終了を命中開始までに収める。下見と通常戦闘の位置・判定を戦闘の刻みで合わせた。
- 発動時の最大間合いは近接射程と踏み込み距離の合計。体の隙間が短いときはその距離で進む量を制限する。止まった攻撃にも通常の再使用間隔がある。
- 地面の移動規則と門の所有を使う。移動するユニット同士には既存の押し合いが働く。空中の兵種および旧戦闘DLLでは、踏み込みのない固定点攻撃として扱う。
- 下見は平地での最大間合いの例。実戦では地形・相手の移動で位置と命中が変わる。戦場内の演出・粒子には変更を加えていない。

## 変更

| ファイル | 内容 |
| --- | --- |
| `scripts/combat_skill.gd` | 任意の `lunge` 設定を検査し、既存の固定点攻撃の設定として戦闘へ渡す |
| `scripts/strategy/combat_skill_editor.gd` | 距離と時間帯の入力、下見の使用者の位置、旧DLLの案内 |
| `native/core/battle_core.{h,cpp}` | 発動時の方向、時刻ごとの移動、通過セル、移動後の位置と高さでの命中 |
| `native/godot/battle_native.{h,cpp}` | 設定の受取と旧DLL判定用の `supports_lunge_strike()`。固定点攻撃の表示は既存の命中点と時間の形式を維持 |
| `bin/libbattle.windows.x86_64.dll` | 追跡済みのWindows用ビルド |
| `tests/check_lunge_strike.gd`、`tests/editor_lunge_strike.gd` | 戦闘計算と新規作成から再開・戦闘までの回帰確認 |

## 試験

旧DLLで計算試験を先に実行。踏み込みの未実装に由来する失敗20件を確認し、従来の槍の判定は通った。最終候補では命中と同じ刻みで高さが変わる場合、戦闘中に相手や使用者が倒れる場合も追加した。

Godot 4.7.2 の公式ランナーを対象10本に絞って実行。Windowsの前景で操作画面と通常戦闘も描画し、Godot側から編集画面のコントロールを操作した。画面記録はローカルに2枚。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| `check_lunge_strike` | 28 | 0 | |
| `check_fixed_strike` | 11 | 0 | |
| `editor_lunge_strike`（1920×1080） | 17 | 0 | |
| `check_determinism` | 合格 | 0 | `cb28a9fe94cc8b20` |
| `check_switch` | 合格 | 0 | `cff916ab0a8e1e91` |
| `check_strategy` | 合格 | 0 | `dcedb91280542acf` |
| `check_climb` | 15 | 0 | `13ab8986ad71cb77` |
| `check_effects` | 22 | 0 | `82ce807572a4cf71` |
| `check_terrain_effects` | 16 | 0 | `e98d8714e5bed192` |
| `check_move_types` | 20 | 0 | `e451754a4e21329a` |

既存の照合値は7本一致。実行対象の変更9ファイルを作業差分と照合。公開前に試験末尾の余分な空行だけを削除した。Issueの許可を一時仕様書へ転記して行った範囲検査は OK 9件、NG 0件。

## 画面で確かめる手順

1. 戦略マップエディターで「技を作る…」を開き、「槍突きを追加」を押す。
2. 判定開始を0.30秒、踏み込みを1.50マス、開始0.10秒、終了0.30秒にする。
3. 下見のつまみを0.10→0.20→0.30→0.10秒と動かし、青い使用者の点と命中の表示を確認する。
4. 人材に割り当て、保存して開き直す。平地で敵に近づくと、一度進んでから判定する。閉じた敵の門や崖に止められれば当たらない。

## Windowsのビルド

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。#381の作業場のキャッシュを用い、公式コマンドでソースコミット `92ff657` をビルドした。

```powershell
scons platform=windows target=template_release use_mingw=yes
```

終了コード0。DLLのSHA-256は `0be28f4bf696c4af8f1b179e57479f56a366d6d2b5d49652a869e4e98b9c403d`。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `<SDK>\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ … -shared -o <作業場>\bin\libbattle.windows.x86_64.dll … <SDK>\bin\libgodot-cpp.windows.template_release.x86_64.a …
scons: done building targets.
```

## コミット

- `92ff657` 固定点攻撃に地上の踏み込みを加える
- 技エディター、Windows DLL、回帰試験とこの報告を後続コミットに収録。
