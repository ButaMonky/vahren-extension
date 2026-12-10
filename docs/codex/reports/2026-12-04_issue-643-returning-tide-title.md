# 作業報告　#643 通常タイトルから『返し潮の灯台』を遊ぶ

- 開始点 `44fb1c5ff2b84d740d7fddc5eccf89efa7cdccc5`
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-returning-tide-title`
- ブランチ `codex/returning-tide-title`

## 結果

通常の戦略タイトルに「『返し潮の灯台』を遊ぶ」に相当する作品ボタンを追加した。押すと汐杭の舟組と岬守の烽火隊を選べる。どちらも固有の序章と初戦の案内へ進む。この段階では灯台城は地図に出ない。

既存の同梱作品『潮を越えて、石の砦へ』と同じ読み込み経路を使う。標準シナリオへの戻り方、ロード、作者画面の入口は従来通り。

![通常タイトルから開いた『返し潮の灯台』の勢力選択](images/returning-tide-title.png)

## 確認

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `editor_returning_tide_title.gd` 画面なし | 28 | 0 |
| 同、Windows 1920×1080、Radeon OpenGL | 29 | 0 |
| `editor_harbor_title_entry.gd` 画面なし | 8 | 0 |
| 変更範囲 | 4 | 0 |

実装前は東西とも入口が見つからず2件失敗した。実装後は通常のボタン信号で両勢力の序章を開き、画面内に操作が収まることを実描画と画面写真で確かめた。この試験の範囲は序章から初戦の出撃待ちまで。

## 手で確かめる

1. 戦略画面を通常起動し、タイトルの「返し潮の灯台」を遊ぶボタンを選ぶ。
2. 汐杭の舟組か岬守の烽火隊を選び、序章の「次へ」「戦略地図へ」を押す。
3. 東西で最初の出撃先が異なることを確かめる。

変更は `strategy_main.gd` のタイトル部、専用試験、画像と報告書。試験は Godot console に `--path prototypes/09_strategy --script res://tests/editor_returning_tide_title.gd` を渡す。再撮影は実描画で `VAHREN_TIDE_TITLE_CAPTURE` に PNG の絶対パスを指定する。
