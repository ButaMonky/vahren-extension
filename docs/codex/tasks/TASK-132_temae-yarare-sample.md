# TASK-132：手前やられ（画面に張り付く）演出の見本（大人の女性キャラ・少し色っぽく）

- 元の Issue：#848。作者の依頼（2026-12-05）：見本を作る指示を Codex に出す。
- 起点：`prototypes-02-09` の最新。枝：`codex/temae-yarare-sample`。対象：`prototypes/09_strategy`。
- 試験：`tests/check_temae_yarare_sample.gd`（新規）。報告書：`docs/codex/reports/YYYY-MM-DD_issue-848-temae-yarare-sample.md`。
- Claude が先に作った仮の動き（3.6 秒、図形の仮の絵）：飛んでくる → 画面に当たって白く光る・揺れる・ひびが入る → 手のひらを画面に当てたまま痛がる → 傾きながらずり落ちる。この流れを、ゲームの演出の仕組みで、ちゃんとした絵で作り直すのがこの作業。

## 作者の決定
- 絵は**ドット絵でなくてよい**（立ち絵・一枚絵の解像度。なめらかな拡大・回転を許す）。
- 見本のキャラは**大人の女性で、少し色っぽい感じ**。
- 動かすのは moho 風の道具（ボーン・動き＝motion maker の motion.json）。

## 絵の決まり（ImageGen で作ってよい。ほかのゲーム・作品の絵や既存のキャラに似せない）
- オリジナルの**大人の女性**（20代に見える）。一般向けのゲームに入れられる範囲：色っぽさは表情・しぐさ・体の線・服（例：肩の出たドレス、長い髪）で出し、裸・下着・性的な姿勢は描かない。子どもっぽく見える見た目にしない。
- 胸から上（バストアップ）＋画面に押し当てた片手。透明背景の PNG。縦 1600px 前後。
- ボーンで動かすため、**部品に分けて**用意する（重なりの後ろの部分も塗っておく）：
  `hair_back.png`・`body.png`（胴と肩と服）・`neck.png`・`head.png`（輪郭と耳）・`hair_front.png`・`arm_upper.png`・`arm_lower.png`・`hand_pressed.png`（ガラスに押し付けて平たくなった手のひら）・顔の部品（表情差分）`face_ouch.png`（ぎゅっと目をつぶり歯を食いしばる）・`face_dizzy.png`（ずり落ちる時の困り顔・目が回っている）・`face_blush.png`（照れた顔、最後に一瞬）。
- ひび：`glass_crack.png`（白い放射状のひび、透明背景、1280×720 の画面の 1/2 ほど）。自作でも ImageGen でもよい。
- 置き場所：`library/共通/motions/temae_yarare_sample/`。`provenance.md` に「ImageGen で生成・この作品のために作成・第三者の絵を使っていない・生成に使った指示文」を書く（#684 の報告と同じ書き方）。

## 作るもの
1. **ボーン**：`motion.json`（format `vahren-motion` version 1、`library/共通/motions/original_marsh_guardian/motion.json` と同じ形）。骨：root → body → neck → head（顔の部品は head に付ける）、body → arm_upper → arm_lower → hand。髪の前・後ろは head に付け、少し遅れて揺れる。
2. **動き（clips）**：
   - `slam`（0.35 秒）：小さく遠く → 手前へ大きく。回転しながら飛び、最後に手を前に出して当たる。
   - `stuck`（1.6 秒）：当たった瞬間に少し横に広がり縦に縮む（つぶれ）→ 戻る。小刻みに震える。顔は `face_ouch`。髪がばさっと遅れて落ち着く。
   - `slide`（1.2 秒）：手のひらが下へこすれる（hand の位置を下へ）、体が傾き、顔は `face_dizzy`。下へ加速して画面の外へ。
3. **演出（戦略イベントと共通の演出の台本）**：`data/strategy/` の見本作品ではなく、新しい見本の演出ファイル `data/battle/cutscenes/temae_yarare_sample.json` に1本（戦闘の演出トラックから参照できる形。既存の battle_cutscene.gd の読み方に合わせる）。中身：
   - 0.00〜0.35：ボーンの絵（clip slam）。
   - 0.35：画面の色を白く（0.06 秒で最大、0.2 秒で戻る）＋カメラの揺れ（今ある cutscene_camera_shake）＋ひびの絵を出す。
   - 0.35〜1.95：clip stuck。
   - 1.95〜3.15：clip slide。ひびは 1.2 秒で消える。
   - 効果音の枠（音は入れない。名前だけ `ko_glass_hit`）。
4. **戦闘で見せる見本**：試作の戦闘（`data/stage.json` を写した `data/stage_temae_yarare.json`）の地図ギミックに「戦略演出」トラック（cutscene）を足し、戦闘開始 5 秒で上の演出を再生する。`遊ぶ_手前やられ.bat` を足す。
   - きっかけ（ユニットが倒れたとき）・役者の枠（倒れたユニットの絵を当てはめる）・出す層の選択は**この作業では作らない**（#848 の本番。仕様は後で Claude が書く）。今ある層（演出は一番上）のまま。

## さわってよいファイル
`library/共通/motions/temae_yarare_sample/`（新規一式）、`data/battle/cutscenes/temae_yarare_sample.json`（新規）、`data/stage_temae_yarare.json`（新規）、`遊ぶ_手前やられ.bat`（新規）、`tests/check_temae_yarare_sample.gd`（新規）、報告書。既存のスクリプトは**変えない**（足りない所があれば報告書に書く）。

## 試験（tests/check_temae_yarare_sample.gd）
1. motion.json が読める（Rig.load_file）。骨と部品の数、clip slam・stuck・slide がある。部品の絵がすべて読める。
2. 演出ファイルが読め、長さが 3.15 秒前後、白い画面・揺れ・ひび・ボーンの絵のトラックがある。
3. 見本の戦闘を画面なしで 8 秒まわし、5 秒の時点で演出が始まり、終わったあと戦闘が続く（エラーなし）。
4. xvfb で 5.0・5.6・6.8・7.6 秒の画面を書き出し、報告書に貼る（張り付いた所・ずり落ちる所が見えること）。
5. `provenance.md` がある。

## 報告書に書くこと
- 作った絵の部品の一覧と、生成に使った指示文。
- 動かしてみて、今の演出・ボーンの仕組みで足りなかった所（例：役者の枠、層の選択、ヒットストップ）。#848 の本番の仕様に使う。
