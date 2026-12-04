# 薄明の川渡しで、マントの変形を作って渡す（#554）

[編集できる作品](cape-mesh-loop/作品/シナリオ.json)と、[作者画面の見本](cape-mesh-loop/作者見本.png)を用意した。起点は `b267b4b172f81c98b0525a461aa17f0de76a2eb3`。任意メッシュ #240 と筆の重み #243、演出からボーン編集を開く #538 を使った。製品の変更はない。

## 作って試す

1. 作品フォルダーを複製する。「戦略マップを作る」で中の `シナリオ.json` を開き、「イベントを作る」で「薄明の川渡し」から「川風に揺れる裾」の演出を選ぶ。ゲームでは、この作品の青・赤どちらの勢力から始めても同じ演出を流す設定にしてある。
2. 手前の青いマントと奥の赤いマントを見比べる。0.60秒で川風の動きに入り、1.22秒に移すと `river_wind` の0.62秒になる。
3. 手前の帯を選び、「素材と時間」の「現在の姿勢をボーン編集…」を押す。「組み立て」に切り替え、骨と絵のツリーで「マント」を選ぶ。「骨の重みを塗る…」で「風を受ける裾」の骨と7番の頂点を選び、35％から95％に変更して「適用」する。
4. 「動き」に戻すと0.62秒の下見を続けられる。「別名保存して戻る…」で、現在の帯だけに新しい動きを割り当てる。PNGの見本はこの状態。奥の帯は元の動きに割り当たった状態で、両方を見比べられる。
5. 再生線を1.58秒から1.22秒へ戻す。作品を保存し、移すときは作品を書き出してフォルダーごと渡す。

背景・人物・布はこの見本用のドット絵。マントは手前と奥の画像を差し替え、三角形10面・頂点10個と3本の骨で変形する。肩を留め、中央と裾を別々のタイミングで動かす。再生時間は1.60秒。裾の位置キーは骨の局所座標の絶対値で、始点と終点を基準の24pxにそろえた。

## 確認

Godot 4.7.2、Windowsの互換レンダラー、1920×1080。入力はアプリ内へ渡し、共有ポインターは使わなかった。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| マントの制作、逆シーク、再読込と作品移設・画面 | 32 | 0 |
| 同専用試験・ヘッドレス | 24 | 0 |
| 既存のメッシュの重みと演出・画面 | 26 | 0 |
| 既存の演出から動きの別名編集・画面 | 30 | 0 |
| 既存のメッシュの重み・計算 | 21 | 0 |

ループの継ぎ目と逆シークでは、手前と奥それぞれの領域を画素単位で比較した。35％から95％に変えると肩が止まったまま裾が動き、手前の領域に画素差が出て、元のリグを使う奥の領域は画素が一致した。元の素材を参照できない場所に外し、移設先の戦略イベントで1.22秒と1.58秒を表示して、両方向の全頂点と布の5点ずつの色が一致した。作品の狙いは戦略演出で、通常戦闘への新規取り込みと描画時間の計測は今回の検証に含めていない。

試験 `prototypes/09_strategy/tests/editor_cutscene_cape_mesh_loop.gd`。作業コピーと異なる場所で実行する場合は、`VAHREN_CAPE_MESH_PROJECT` に元の作品フォルダーを指定する。ログは `%TEMP%/vahren-554-suite-dec04`。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-04_cape-mesh-loop.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/assets/cloak_far.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/assets/cloak_near.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/assets/guide_far.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/assets/guide_near.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/assets/river.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/assets/river_guide.json（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作品/シナリオ.json（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/cape-mesh-loop/作者見本.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_cutscene_cape_mesh_loop.gd（許可：prototypes/09_strategy/tests/editor_cutscene_cape_mesh_loop.gd）
結果：OK 10 件、NG 0 件
```
