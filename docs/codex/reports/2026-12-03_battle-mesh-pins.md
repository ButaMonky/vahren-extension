# 通常戦闘の部隊に3×3の格子を使う

## 1. まとめ

「ボーン・動き」で3×3の格子を付けたPNGを、通常戦闘で動く部隊のパーツにも使える。手前・奥の絵、左右反転、地面の高さ、ほかのパーツとの重ね順、地形で隠れる部分を既存の戦闘画面で描く。

![通常戦闘で布の端を固定して中央を曲げる](images/battle-mesh-pins.png)

## 2. 決めたこと

- 画像を複製せず、既存のアトラス上にある絵の4区画を使う。奇数幅・高さでも小数の半分に分け、9点から8三角形を部隊の描画へ渡す。地図を切り替えて描画を引き継ぐときも、画像の範囲と寸法を引き継ぐ。
- 左右反転したときに対角線に沿って画素が欠けることを見つけた。画面上のごく小さい距離にそろえて境界を片側に描かせることで、手前・奥両方向の反転でも欠けが出ないことを確認した。
- 同じ兵種・向き・動きで再生時刻も完全に一致する部隊は、そのフレームだけ同じ描画データを使う。槍の突く先は部隊ごとなので個別に計算する。WindowsのDLLや戦闘判定のコードは既存のまま。
- 作業元 `6c364a9`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-battle-mesh-dec03`。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080の通常戦闘・手前/奥と左右反転4方向・継ぎ目・地形で隠れる順・アトラスの引き継ぎ | 14 | 0 |
| 画面での既存の四隅変形 | 9 | 0 |
| 画像範囲と8三角形の座標の比較 | 5 | 0 |

奇数の33×21pxと25×19pxの画像を使用。4方向で布の内側の全画素を調べた。測定用の96体を配置し、各条件で12フレームを捨て、続く84フレームの `BattleView.advance` に要したCPU時間を比較。画面との同期待ちは含まない。

| 96体の描画更新 | 中央値 | 95パーセンタイル |
| --- | ---: | ---: |
| 変形なし | 1.451ms | 2.007ms |
| 3×3の格子あり | 1.479ms | 1.911ms |

1. 「ボーン・動き」でPNGパーツを「格子で変形（3×3）」にし、ピンを骨につないで保存する。
2. 人材に保存した動きを割り当て、通常の戦闘で手前・奥の方向に移動する。
3. 布の固定した端や中央の曲がりと、地形で隠れる順を確認する。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_battle-mesh-pins.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/battle-mesh-pins.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/rig_battle_view.gd（許可：prototypes/09_strategy/scripts/rig_battle_view.gd）
OK  prototypes/09_strategy/shaders/sprite_batch.gdshader（許可：prototypes/09_strategy/shaders/sprite_batch.gdshader）
OK  prototypes/09_strategy/tests/editor_battle_mesh_pins.gd（許可：prototypes/09_strategy/tests/editor_battle_mesh_pins.gd）
結果：OK 6 件、NG 0 件
```
