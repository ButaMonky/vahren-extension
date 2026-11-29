# パスに沿った高さ・幅・ぼかしの編集

## 1. まとめ

道筋のどこで高くするか、広くするか、縁をぼかすかを別々の曲線で決められる。普段は3本を重ねて表示し、「3本を比較」で同じ距離に沿った3段表示へ切り替える。どちらも選択した色の線だけを編集する。

![高さを編集中。縦線と地図上の水色の印は同じ距離を示す](images/path-easing-tabs.png)

![3段で比較しながら橙の幅を編集する。左右の地図も同時に更新される](images/path-easing-compare.png)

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

## 5. 作業の起点と範囲検査

元のコミットは `c46bd1a8d11f205a1aaba3e45cf3c1a9925492ee`。作業場所は `C:/Users/Saito/.codex/.chatgpt-projects/g-p-6ac2cd94e3ec81918581f7710c715c76/vahren-extension`。パスの高さ道具（TASK-097）が参照する TASK-068 の共通範囲を使用。

```text
OK  docs/codex/reports/2026-11-29_path-easing-tracks.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/path-easing-compare.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/path-easing-tabs.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/curve_editor.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/curve_precision.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_carve.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_model.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_tool.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_tracks_panel.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/path_tracks_panel.gd.uid（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/point_fields.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/precision.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/scripts/editor/repeat_curve.gd（許可：prototypes/09_strategy/scripts/editor/**）
OK  prototypes/09_strategy/tests/editor_path_easing_tracks.gd（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_easing_tracks.gd.uid（許可：prototypes/09_strategy/tests/**）
OK  prototypes/09_strategy/tests/editor_path_height_tool.gd（許可：prototypes/09_strategy/tests/**）
結果：OK 17 件、NG 0 件
```
