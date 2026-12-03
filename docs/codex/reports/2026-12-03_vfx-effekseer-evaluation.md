# 外部VFX素材の隔離検証（Issue #265）

- 開始点 `5c993ed6eba4113a41e41995878f11c84ae30bee`、ブランチ `codex/vfx-effekseer-evaluation`
- 検証作品 [火・煙・閃光と専用試験](vfx-effekseer-evaluation/)。自作の画像3枚と効果3点を同梱した。Windows x64、Godot 4.7.2、AMD Radeon、製品と同じ Compatibility レンダラーで実行した。

## 確認結果

| 項目 | 結果 |
| --- | --- |
| 作成・Godotでの読込 | 自作の火・煙・閃光を Effekseer 1.80.5 で `.efkefc` に変換。アドオン1.80.5.1で各効果の画素と色を確認した。 |
| 一時停止・視点 | 一時停止中の画素は一致し、再開後は変化した。2Dカメラを横に70 px動かすと、閃光の比較対象4,048画素が同じだけ移動した。3D・分割画面は未確認。 |
| 逆方向の再評価 | Godotの公開APIにシークやコマ指定がない。火を45コマまで進めた後、停止して先頭から12コマ再生し、新規の12コマ時点と画素が一致した。直接シーク、長尺での応答、任意の時間刻みでの一致は未確認。 |
| 持ち運び | 効果・相対参照の画像・同じアドオンを新しいプロジェクトフォルダーへコピーした。インポートキャッシュを引き継がず、別のアプリデータ保存先で再インポートした描画のSHA-256は送り側と一致した。 |
| 欠落時 | 火の画像を外しても効果ファイルは読み込まれ、火は白く表示された。欠落画像のパスはログに出た。効果ファイル自体を外した場合は、そのパスを含む読込エラーで再生できなかった。作者向け画面の指摘・修復操作は製品に組み込んでいない。 |
| 対応環境・配布 | 公式の安定版は Godot 4.7 の修正を含む。実機確認はWindows x64。ランタイムとアドオンはMITで、再配布では著作権・許諾表示を同梱する。エディターを同梱する場合は `LICENSE_TOOL` の依存ライブラリ別の条件も適用される。公式の配布物はこの差分に含めていない。 |

[Godotアドオン安定版](https://github.com/effekseer/EffekseerForGodot4/releases/tag/1.80.5.1) · [APIリファレンス](https://effekseer.github.io/Help_Godot/v4/ja/api-reference.html) · [アドオンのライセンス](https://github.com/effekseer/EffekseerForGodot4/blob/1.80.5.1/LICENSE) · [エディターのライセンス](https://github.com/effekseer/Effekseer/blob/1805/LICENSE_TOOL)

## Windowsの計測

1920×1080、垂直同期を切り、空の画面と3効果の再生中を各120描画フレーム計測した。効果ありの計測中は再生速度を0.12に落とし、アドオンが返したインスタンス数は90～92。GPU時間は Godot のビューポート計測、フレーム間隔は描画完了の間の実時間。単位はms。

| 条件 | GPU 中央値 / p95 / 最大 | フレーム間隔 中央値 / p95 / 最大 |
| --- | ---: | ---: |
| 空 | 0.235 / 6.100 / 8.976 | 2.920 / 10.257 / 14.499 |
| 火・煙・閃光 | 0.434 / 6.781 / 9.761 | 3.192 / 10.573 / 14.099 |

## 採用条件

| 用途 | 条件 |
| --- | --- |
| 既存の章・戦闘でコマを前後に動かす | 既存の粒子は時刻とシードから画素を再現できる。今回のアドオンで同じ操作を提供するには、直接のコマ指定か、先頭からの再評価が長い演出でも間に合うことを計測する必要がある。 [既存粒子の試験と別条件の過去計測](2026-12-03_cutscene-particles.md) |
| 外部VFXを作者が別環境に渡す | 効果と画像などの依存関係を列挙して相対配置を持ち運び、受け取り側でアドオンの版・依存素材・再生可否を検査する必要がある。現行の作品書き出しで外部VFXを扱う機能は今回の範囲外。 |
| Windows以外・負荷の大きい場面 | 公式の対応表と実機検証を分ける。2Dカメラと3効果の隔離計測まで。戦場に重ねた場合の描画時間、3Dの視点、他OS・配布ビルドは未確認。 [公式の対応環境と描画制限](https://effekseer.github.io/Help_Godot/v4/ja/introduction.html) |

## 専用試験

| ケース | 成功 | 失敗 |
| --- | ---: | ---: |
| 送り側 | 13 | 0 |
| 受け取り側（別フォルダー、新規インポート） | 13 | 0 |
| 火の画像を外す（意図した失敗） | 12 | 1 |
| 火の効果を外す（意図した失敗） | 0 | 1 |

送り側・受け取り側の描画SHA-256は `eb614b4137c1a93e17443cad341ef756d48144d20467a3c6a9df991221e47348`。範囲検査は10件合格、失敗0件。

## 再現手順

1. [検証作品フォルダー](vfx-effekseer-evaluation/) を作業用の別フォルダーへコピーし、公式ZIPの `addons` を同じ階層に置く。 [アドオン 1.80.5.1](https://github.com/effekseer/EffekseerForGodot4/releases/tag/1.80.5.1)
2. Godot 4.7.2で `--headless --path <コピー先> --editor --import` を実行し、続けて `--path <コピー先> --resolution 640x360 --fixed-fps 60 --script res://probe.gd` を画面付きで実行する。
3. 計測は `--path <コピー先> --resolution 1920x1080 --disable-vsync --script res://probe.gd -- measure`。欠落の再現は別コピーで `effects/textures/fire.png` または `effects/fire.efkefc` を外し、新規インポートする。
4. 効果を作り直す場合は `python make_fixtures.py effects` の後、Effekseer 1.80.5 の `Tool/bin/Effekseer.exe -cui -in <効果>.efkproj -o <効果>.efkefc` を3点に実行する。 [公式ツールと変換方法](https://effekseer.github.io/Help_Tool/ja/ToolReference/index.html#id13)
