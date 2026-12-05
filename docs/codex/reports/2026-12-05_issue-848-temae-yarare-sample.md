# TASK-132 手前やられの見本

戦闘開始5秒で、成人女性の自作キャラが画面手前に飛び、白い光・揺れ・ひびとともに張り付いて、表情を変えながら滑り落ちる。3.15秒の台本で、背後の戦闘は進み続ける。

![通常戦闘の5.0・5.6・6.8・7.6秒](images/temae-yarare-frames.png)

| 確認項目 | 結果 |
| --- | --- |
| 骨・素材 | 9本の骨、8個の表示パーツ、通常の頭部と3表情の透明PNG。髪と手を別に動かせる。 |
| 動き | `slam` 0.35秒、`stuck` 1.60秒、`slide` 1.20秒。張り付きでつぶれ、揺れてから戻る。 |
| 戦闘台本 | 戦闘開始5.0秒から8.15秒まで再生。白い光、画面内の揺れ、手のひらからのひび、無音の `ko_glass_hit` 枠。 |
| 試験 | Windows・Godot 4.7.2でヘッドレス48件成功、失敗0。1920×1080の実画面53件成功、失敗0。画像は指定の4時点を1枚にまとめた。 |

## 手で確かめる

1. `prototypes/09_strategy/遊ぶ_手前やられ.bat` から見本戦闘を起動する。
2. 開始5秒から、飛来、画面に手をつく、痛がる、困り顔と照れ顔を見せてずり落ちる、の順を見る。
3. 再生後も戦場が動くことを確認する。動きの編集には「ボーン・動き」で素材フォルダーの `motion.json` を開く。

## 素材と出所

- `hair_back.png`、`body.png`、`neck.png`、`head.png`、`hair_front.png`、`arm_upper.png`、`arm_lower.png`、`hand_pressed.png`、`face_ouch.png`、`face_dizzy.png`、`face_blush.png` はこの見本用に ImageGen で作成し、部品に切り出した。頭部と表情は同じ外寸・支点。ひび `glass_crack.png` は自作。
- 指示文の全文と生成・切り出しの出所は素材の [provenance.md](../../../prototypes/09_strategy/library/共通/motions/temae_yarare_sample/provenance.md) に記録した。

## 本番で残ること

- 戦闘不能や吹き飛ばしからの発火、倒れた本人の素材への差し替え、HUDの上下を選ぶ機能、戦闘自体へのヒットストップ。今回の揺れは演出レイヤーのカメラにかかる。
- 既存の戦闘ロード経路に合わせ、参照ファイルをギミック形式にし、その中に演出を1本置いた。戦闘本体や既存スクリプトに差分なし。
- 起点 `3ef9446d`、作業枝 `codex/temae-yarare-sample`、作業場所 `%TEMP%/vahren-vt-author-audit-dec05`。

範囲検査は OK 20、NG 0。
