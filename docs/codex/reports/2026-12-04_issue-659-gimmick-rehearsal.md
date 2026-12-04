# #659　三つの地形変化を時間移動する稽古場

24×16マスの自作地図に「木柵裏の盛り土」「渡り場の踏み段」「東端の岩棚」を同梱した。戦闘開始時、3秒後、6秒後にそれぞれ始まり、2秒かけて別の1マスの高さを変える。踏み段は土、岩棚は岩へ変わる。 [稽古場の地図](../../../prototypes/09_strategy/data/maps/a01_gimmick_rehearsal.json)

| 戦闘全体の下見の位置 | 盛り土の高さ | 踏み段の高さ | 岩棚の高さ |
| --- | ---: | ---: | ---: |
| 0.1 秒 | 4 | 4 | 4 |
| 2.4 秒 | 12 | 4 | 4 |
| 5.4 秒 | 12 | 16 | 4 |
| 8.6 秒 | 12 | 16 | 20 |

## 確認できたこと

Windows・Godot 4.7.2のヘッドレスで専用試験92件成功、0件失敗。既存のイベント一覧14件、時間移動と経路5件も成功した。同梱の台本を読み込んでから、同じ地形の空のイベント一覧に既存の画面部品で3件を作り直した。新規、名前の確定、開始秒、トラック追加、地形の記録と決定を各部品の処理で通した。記録中のマスの変更には制作画面の地形更新・履歴処理を使った。

- 個別の下見では一覧から選んだ台本だけが地形を変える。別の台本に移ると時刻は0秒へ戻る。最初の台本に戻っても設定した差分は残る。
- 全体の下見では8.6秒に3件が重なり、選択を「渡り場の踏み段」に変更しても同じ時刻と地形を保つ。0.1秒へ戻すと、3か所の高さと地形種類が元へ戻る。
- 時間軸の押下・移動・解放を既存の `TimelineView._gui_input` に渡した。高さと地形種類を解放より前に読み、上表の状態を確認した。全体の下見を進めたまま作業ファイルを保存し、開き直すと元の地形と3件の台本が残った。再度進めても上表を再現した。

## 実画面の確認

Windowsの1920×1080実ウィンドウとヘッドレスの初回試験で、ビューポートに試験から送ったマウス入力は、ポインターが「戦闘全体の下見」とイベント一覧に乗るところまで確認できた。押下・解放で選択を変更するところは、今回の試験からは確認できなかった。専用試験の通常モードは既存のボタン・一覧のシグナルと時間軸の入力処理を直接通す。 `--viewport-input` では試験用ビューポートから入力を送り、入力で選択できることも検査する。物理マウスによる操作と描画の目視は残る。

#592は既存の時間軸とミニマップでポインターの形・押下・スクロールを扱う。#630はクリック待ちを含む演出の時間軸の設計。本試験に使ったのはマップギミックの個別・全体の下見。 [#592](https://github.com/ButaMonky/vahren-extension/issues/592) [#630](https://github.com/ButaMonky/vahren-extension/issues/630)

## 手順

1. 地図の制作画面で「三つの地形変化の稽古場」を開く。「マップギミック」で3件のイベントを順に選ぶ。
2. 個別の時間軸の目盛りを2.4秒へ進め、0.1秒へ戻す。次に「戦闘全体の下見」を入れ、上表の時刻を往復する。
3. 8.6秒で作業ファイルを保存し、開き直す。元の地形が見え、同じ時刻へ動かすと3件の変化が揃う。

```powershell
godot --headless --path prototypes/09_strategy --script res://tests/editor_a01_gimmick_rehearsal.gd
godot --path prototypes/09_strategy --windowed --resolution 1920x1080 --rendering-driver opengl3 --script res://tests/editor_a01_gimmick_rehearsal.gd -- --viewport-input
```

起点 `fc1a8dc052f51464addb0ab7e268148e96e0f0ba`。枝 `codex/a01-completion`。 [#659の担当範囲](https://github.com/ButaMonky/vahren-extension/issues/659#issuecomment-7403522558)

```scope
allow: prototypes/09_strategy/data/maps/a01_gimmick_rehearsal.json
allow: prototypes/09_strategy/tests/editor_a01_gimmick_rehearsal.gd
allow: docs/codex/reports/2026-12-04_issue-659-gimmick-rehearsal.md
```
