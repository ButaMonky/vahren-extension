# 枠・残像・部分合成を重ねた演出の点検

## 1. まとめ

#784（親 #663）。枠の上にはみ出す立ち絵と残像、部分合成内の白黒、明るい模様の発光とゆがみを一場面に重ねた。編集の下見、戦略イベント、移した作品で始めた通常戦闘の6観測点が各色成分で0.08未満の差に収まり、逆方向に再生位置を戻すと各画面で同じ絵に戻った。通常戦闘に遅いフレームがあり、#785 に切り出した。

開始コミット `46440cb3a91a7abea96fee86b7baeddcd357baa7`。作業場所 `%LOCALAPPDATA%/Temp/vahren-lua-author-reference-671`。

| 確認 | 結果 |
| --- | --- |
| マスク・重ね順 | 枠の上は橙の絵がはみ出し、横は背景色。動く絵の後ろに薄い残像2コマ。別の合成内で指定の部分だけ白黒、マスクの外は背景色 |
| 発光・ゆがみ | 同じ矩形で帯が重なり、帯の終了後は消えて明るい模様の画素が変化。巻き戻しで観測画素が戻る |
| 保存・持ち運び | 台本を保存して再読込し、地図をゲーム用に書き出して作品に同梱。書き出し先を移動し、元の地図と素材フォルダを改名した状態で通常戦闘を起動 |
| 通常戦闘 | Lua の指定時刻に演出開始。終了後は戦場に戻り、音が停止 |
| 範囲 | 専用試験・報告書・画像。製品、戦闘計算、地図の読み書きへの変更なし |

## 2. 試験と計測

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `editor_layered_cutscene_parity.gd` ヘッドレス | 42 | 0 |
| 同じ試験の実画面 1920×1080 | 63 | 0 |

Godot 4.7.2、OpenGL Compatibility、AMD Radeon Graphics。垂直同期を切り、8回のウォームアップ後に、時刻を変える処理から描画完了信号までの実時間を60回計測。通常戦闘の計測中は戦闘の進行を止めている。GPU単独の計測と、戦闘進行中の最悪値は未確認。

| 画面 | p50 | p95 | 最大 |
| --- | ---: | ---: | ---: |
| 編集の下見 | 5.14 ms | 6.45 ms | 14.57 ms |
| 戦略イベント | 6.26 ms | 7.56 ms | 7.85 ms |
| 通常戦闘 | 7.21 ms | 24.96 ms | 30.47 ms |

再現はプロジェクトで `--windowed --resolution 1920x1080 --rendering-driver opengl3 --script res://tests/editor_layered_cutscene_parity.gd`。検証用の原色画像は試験が生成し、編集の下見と戦略の再生では元のフォルダから画像を読み、運搬後の戦闘では同梱ファイルを読む。

![検証用の演出を0.5秒に合わせた編集の下見](images/2026-12-04_issue-784-layered-cutscene.png)

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-784-layered-cutscene.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-784-layered-cutscene.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_layered_cutscene_parity.gd（許可：prototypes/09_strategy/tests/editor_layered_cutscene_parity.gd）
結果：OK 3 件、NG 0 件
~~~
