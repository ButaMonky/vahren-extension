# Issue #245 骨付きの動きを透過スプライトシートに書き出す

## 1. まとめ

モーション編集の「シート書き出し…」から、選んだ動きと向きを既存のコマ送りで使える素材として書き出せる。秒間コマ数と余白を設定し、コマの絵と足元の支点を下見できる。

| 項目 | 結果 |
| --- | --- |
| 待機と槍突き | 手前・奥を別々に書き出し、既存のコマ送りで4組を読み直した |
| 絵と足元 | 透過PNGの色、余白、等寸のコマ、全コマ共通の足元を確認した |
| 表示時間 | 5 FPS の槍突きは4コマ。元の尺0.78秒に合わせ、最後のコマは0.18秒 |
| 再現と持ち運び | 別の親フォルダーに出したPNGはバイト単位で一致し、目録のコマ範囲と足元も一致した |

## 2. 変更

| ファイル（`prototypes/09_strategy/` 配下） | 内容 |
| --- | --- |
| `scripts/editor/motion_maker.gd` | 書き出し窓を開き、選んでいる動き・向き・表情・口を渡す |
| `scripts/editor/motion_sprite_atlas_dialog.gd` | 秒間コマ数・余白・コマの選択、足元つきの下見、保存先 |
| `scripts/editor/motion_sprite_atlas.gd` | `prepare()` でコマと寸法を用意し、`render()` で既存の画像パーツを透過描画。 `destination_error()` と `save_library()` で名前を検査して保存 |
| `tests/check_motion_sprite_atlas.gd`、`tests/editor_motion_sprite_atlas.gd` | コマの範囲・時間・向き、UIから既存のコマ送りまでの往復 |

画像は横一列の等寸のコマで、`library.json` へ `frames`、`fps`、`foot`、`durations_ms`、`frame_rects` を保存する。通常・四隅・九点メッシュは既存の姿勢計算と描画を使う。

## 3. 試験と計測

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `check_motion_sprite_atlas` | 8 | 0 |
| `editor_motion_sprite_atlas` | 29 | 0 |
| `editor_motion_key_select` | 18 | 0 |
| `editor_png_animation` | 5 | 0 |

- 初回は関連4本を一括実行。PNGの半透明画素は元のRGB `(0.8, 0.4, 0.2)` に対し `(0.4, 0.2, 0.098)` だった。透過面に合成された色を補正し、元の色と透明度をPNGの再読込で確認した。目録の矩形はJSONの数値を座標へ直して検査した。
- 修正した2本を再確認し、最後の窓の寸法調整後は該当する画面試験を実行した。奥向きの槍突きは1コマ73×42 pxで、足元の十字が見切れずに表示された。最終画面はローカルの `%TEMP%\vahren-motion-atlas-editor-verified.png`。
- 変更範囲の検査は OK 6 件、NG 0 件。Issueの変更範囲を一時ファイルの `scope` に記録し、`tools/check_scope.py` で比較した。

## 4. 手で確かめる

1. モーション編集で見本を開き、待機または槍突きと手前・奥を選ぶ。
2. 「シート書き出し…」を開き、秒間コマ数と余白を設定する。「下見のコマ」を変え、絵の端と黄色の足元を確認する。
3. 書き出し名と親フォルダーを選ぶ。作られたフォルダーにPNGと `library.json` がある。
4. フォルダーごと作品の素材ライブラリの直下に置くと、既存のコマ送りが同じ名前で読める。

## 5. 決定と残った点

- 姿勢は0秒から、指定FPSの各区間の先頭で評価する。各コマの表示時間はクリップの尺まで割り当てる。既存のコマ送りの繰り返し設定は再生側が決める。
- 透明な画面に描いた色は、PNG用のアルファに戻して保存する。空の画像パーツは手前・奥の下見と同じように省き、指定画像の欠落は画面で知らせる。
- 既存の素材IDや同じフォルダー名を検出し、描画前に別名を求める。最大128コマと、既存ライブラリが読める横幅を検査する。
- Windows の Godot 4.7.2・OpenGL で確認した。別の描画方式での画素比較は未確認。

## 6. 作業元

- `origin/prototypes-02-09` の `0e5978c7c5aa58d6c8c7b8e73306f482e4ffbca0`。
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-motion-sprite-atlas-export-dec03`。ブランチ `codex/motion-sprite-atlas-export`。
- 実装は `15e9572`「骨付きの動きを足元つきの透過シートに書き出す」。報告書はその次の「モーションのシート書き出しの検証結果を記録する」。
- 着手と引き継ぎは [Issue #245](https://github.com/ButaMonky/vahren-extension/issues/245)。
