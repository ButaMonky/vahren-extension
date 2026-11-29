# パスに沿った高さ・幅・ぼかしの編集

## 1. まとめ

道筋のどこで高くするか、広くするか、縁をぼかすかを別々の曲線で決められる。普段は3本を重ねて表示し、「3本を比較」で同じ距離に沿った3段表示へ切り替える。どちらも選択した色の線だけを編集する。地図とグラフ間の位置選び、道路の境界線、比較段の拡大とEnter確定に対応した。坂は始点からの高低差を指定できる。地形モードには幅の曲線で地形を塗る道具を追加した。

![高さを編集中。縦線と地図上の水色の印は同じ距離を示す](images/path-easing-tabs.png)

![編集中の幅の段を拡大。左右の地図に外縁の実線とぼかしの開始を示す点線が出る](images/path-easing-compare.png)

## 2. 操作と確認

| 操作 | 結果 |
|---|---|
| 高さ・幅・ぼかしのタブを切り替える | 水色・橙・紫の3本を表示。線が完全に一致する区間にも3色の印が残る。比較表示とタブの切り替えで指した距離を保持する。 |
| 各曲線の「最小」と「最大」を変える | 縦方向の端が表す値を個別に設定できる。両方を同じ値にすると一定になる。幅は片側の距離。ぼかしは設定値を保持し、地図ではその地点の片幅まで効く。 |
| 幅とぼかしに波形を適用する | 高さと同じくベジェ・直線・サイン波・コサイン波・三角波を選べる。パス上の位置で各曲線を別々に評価する。 |
| 真上と斜めを並べて3項目を順に変更する | 各項目で地図の高さと左右両方の描画が変わり、他の曲線とその範囲は保たれた。適用後の高さは下見と全マス一致。開き直して曲線と上下限を復元した。 |
| 1920×1080と1366×768で重なりを調べる | 地図と下パネルの表示領域を分け、タブ・グラフ・適用・キャンセルが収まる。比較中に別の段をクリックしても値は変わらない。 |

## 3. 試験

Godot 4.7.2。関連する画面試験のみを実施。照合値7本の対象になるC++・地図読み書きのコード変更はない。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| editor_path_easing_tracks | 117 | 0 |
| editor_path_height_tool | 102 | 0 |
| editor_path_height | 14 | 0 |
| editor_precision | 51 | 0 |
| editor_path_editing | 30 | 0 |
| editor_curve_repeat | 13 | 0 |
| **合計** | **327** | **0** |

既存の editor_path_height_tool は、廃止した見出し「中心の高さ（縦断）」「幅とぼかし」の検査を3つのタブの表示検査に更新した。同じ箇所で「断面の形」と地形用チェック欄の有無も引き続き検査する。

## 4. 手で確かめる方法

1. 高さモードでパスを2点以上描き、「ベジェパスで高さを決める」を開く。
2. 「幅」の最小を2、最大を8にして直線を右上がりにする。「ぼかし」では上限を4マスにして三角波を選ぶ。
3. 地図を真上と斜めの2画面にし、同じ場所の道幅と縁を見る。「3本を比較」で高さの段をクリックしても、幅を編集中は高さが変わらないことを確かめる。
4. 適用して開き直し、3本の曲線と上下限を確認する。

## 5. 追加した操作と地形版

| 操作 | 実画面で確認した結果 |
|---|---|
| 道の両側を見る | 幅・ぼかしの編集中は、地表に沿う橙の実線が外縁、紫の点線がぼかしの始まり。どちらの表示でも両側の実線と点線を描画画素で確認。 |
| 地図から道の位置を選ぶ | 真上・斜めのどちらの路面をクリックしても、グラフの縦線と数値が対応する距離に移る。道の外を押すと前の距離を保持する。埋め込み窓・独立窓の両方で確認。 |
| 比較中に編集中の段をダブルクリックする | 編集中の段がほかの段のおよそ3倍の高さを取り、残り2段も表示。もう一度で均等に戻る。ダブルクリックで曲線に点は増えない。 |
| Enterで適用する | 地図からでも下パネルからでも適用できる。通常Enter・テンキーEnterを確認。数字の入力中は欄を確定し、長押しの反復では重複適用しない。 |
| 坂を続けて引く | 以前は終点の絶対高度を使っていた。「始点からの高低差」を既定にし、＋12で19→31→43、−9で43→34→25。実画面では真上で引いた坂の先端から斜めでさらに＋8できた。従来の「終わりの高さ」も選べる。 |
| 地形モードでベジェパスを塗る | 道具箱に「ベジェパスで地形を塗る」を追加。選んだ地形と片幅の曲線だけを使う。マスの中心で範囲を判定し、境界上は含む。穴・守り・選択範囲・レイヤーの位置を尊重する。高さと影響度は全マスで保存され、取消・適用・元に戻す・やり直すで地形と曲線がそろう。 |

![地形の道筋と幅を真上と斜めで確認する](images/terrain-path-width.png)

### 追加作業の確認結果

| 画面試験 | 成功 | 失敗 |
|---|---:|---:|
| editor_path_easing_tracks | 117 | 0 |
| editor_path_height_tool | 102 | 0 |
| editor_path_road_guides | 30 | 0 |
| editor_path_lane_input | 24 | 0 |
| editor_ramp_delta | 30 | 0 |
| editor_pick_measure | 70 | 0 |
| editor_terrain_path_width | 29 | 0 |
| editor_terrain_layout | 88 | 0 |
| **合計** | **490** | **0** |

比較中の単クリックは、二打目の有無を判定してから点を確定する。既存の editor_path_easing_tracks の点追加検査も、比較中だけこの確定を待つようにした。C++・地図の入出力に変更はなく、照合値7本と全試験は実行していない。

## 6. 作業の起点と範囲検査

元のコミットは `c46bd1a8d11f205a1aaba3e45cf3c1a9925492ee`。作業場所は `C:/Users/Saito/.codex/.chatgpt-projects/g-p-6ac2cd94e3ec81918581f7710c715c76/vahren-extension`。パスの高さ道具（TASK-097）が参照する TASK-068 の共通範囲を使用。

```text
OK  docs/codex/reports/2026-11-29_path-easing-tracks.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/path-easing-compare.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/path-easing-tabs.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/terrain-path-width.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/curve_editor.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/curve_precision.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/editor_main.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/height_workbench.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/height_workbench_catalog.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_carve.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_model.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_road_overlay.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_road_overlay.gd.uid（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_tool.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_tracks_panel.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_tracks_panel.gd.uid（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/point_fields.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/precision.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/repeat_curve.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/tool_height.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/tests/editor_path_easing_tracks.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_easing_tracks.gd.uid（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_height_tool.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_lane_input.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_lane_input.gd.uid（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_road_guides.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_road_guides.gd.uid（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_ramp_delta.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_ramp_delta.gd.uid（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_terrain_path_width.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_terrain_path_width.gd.uid（許可：prototypes/09_strategy/tests/**）
結果：OK 32 件、NG 0 件
```
