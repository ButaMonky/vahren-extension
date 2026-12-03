# #394 口のPNGが欠けたときの支点

- 作業者 Codex
- 作業日 2026-12-04
- 作業枝 `codex/cutscene-mouth-fallback-pivot`（元 `prototypes-02-09`）
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-motion-mouth-fallback-394-dec04`
- 開始時のコミット `5a052e751b192488edde34cb2ea0a5cbcf6d20c8`
- [作業範囲 #394](https://github.com/ButaMonky/vahren-extension/issues/394)

## 1. まとめ

口の PNG が欠けたとき、代わりに表示する PNG ともとの支点を組にして描く。手前・奥の差し替え用支点と、表情・口の共通支点をそれぞれ使う。

## 2. 仕様の結果

| 項目 | 確認内容 |
|---|---|
| 口が欠けた手前と奥 | 1920 × 1080の演出画面で、口のキー前後で画素が一致した。奥には枠と任意メッシュを使用。 |
| 表情・口の素材 | 欠落時の表情、実際の口パク、巻き戻しの画素を比較した。向き別の支点を省いた旧作品も開いた。 |
| 検査・持ち運び | 既存の試験で、移設した戦略・戦闘の正常な口パクと、素材の欠落を開く前に通知する経路を確認した。 |

## 3. 変更

- `prototypes/09_strategy/scripts/motion_rig.gd` で、口の画像を載せる前に、代わりに描く画像と支点を下見の姿勢に入れる。
- `prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd` で、代わりの PNG を読み込むときに、その支点を描画に使う。枠で切る場合と通常描画で同じ値を使う。
- `prototypes/09_strategy/tests/editor_cutscene_mouth_fallback.gd` で、PNG を生成して上記の発生条件と画素を比較する。

画像と支点の組は下見用の姿勢に保持する。

## 4. 試験

Godot 4.7.2 の Windows 画面、OpenGL 3、1920 × 1080。試験内から画面の再生位置を動かした。旧コードは専用試験で7成功・2失敗。失敗は手前・奥の口画像が欠落したときの支点。

~~~powershell
./tools/run_tests.ps1 -Tests @('editor_cutscene_mouth_fallback','editor_cutscene_mouths','editor_cutscene_mesh_pins','editor_motion_multipart_assets')
~~~

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `editor_cutscene_mouth_fallback` | 9 | 0 |
| `editor_cutscene_mouths` | 44 | 0 |
| `editor_cutscene_mesh_pins` | 21 | 0 |
| `editor_motion_multipart_assets` | 34 | 0 |

範囲検査（指定の許可先、基点 `5a052e7`）は OK 4件、NG 0件。

## 5. 画面で確かめる

1. 上記の専用試験を起動する。差し替え用の支点がある手前・奥、表情、存在する口、旧作品の色付きの印が並ぶ。
2. 0.5秒の口のキーをまたいで再生位置を移動する。欠けた口の箇所ではそのままの位置に代わりの画像が出る。
3. 口の画像がある箇所では色だけが変わる。キー前に戻すと元の色に戻る。

予備の画像まで失われている場合は従来の欠落時の動きに従う。

## 6. コミット

- `Keep portrait pivot when falling back from missing mouth art`
