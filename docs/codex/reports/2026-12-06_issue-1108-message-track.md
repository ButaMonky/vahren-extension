# #1108 演出のメッセージ窓と台詞の編集

## まとめ

演出の「トラックを足す」で「メッセージ窓」を追加し、台詞の時刻、話し手、本文、声、立ち絵の表情、クリック待ちを行ごとに編集できるようにした。帯は台詞の区切りと待ちの印を表示する。元の字幕や簡易会話と、手動で付けた目印は従来の形で開く。

| 項目 | 確認 |
| --- | --- |
| 台詞の制作 | 1920×1080で二人の20行を入力して保存・再読込。一括入力、時刻変更、窓の色、取り消しを試した。 |
| 台詞と演出の時間 | 声・表情・クリック待ちは同じ台詞から計算。公開の再生画面で、二つの停止点、送り、次の場面への移行を確認した。 |
| 持ち運び | 台詞の声と窓画像を作品に同梱し、別フォルダーへ移した作品で再生した。 |
| 窓の形 | 帯ごとに位置・幅・高さ・色・角丸・名前欄と、9分割のPNGを設定できる。 |
| 継続 | #1109 で既読・オート・スキップ・履歴、文字表示中のクリックと設定を扱う。#626 に共通の標準窓、連続した簡易会話の変換、ルビと演出全体の追加確認が残る。今回の窓の設定は帯単位。 |

![メッセージ窓の帯、台詞一覧、再生位置の下見](images/issue-1108-message-track.png)

## 手で確かめる

1. 戦略イベントで演出を開き、「メッセージ窓」のトラックを足す。
2. 右の「台詞を足す…」で本文などを入力する。行を選ぶと再生位置が移る。「編集…」で時刻を変える。
3. 「まとめて入力…」では `@話し手:表情` の下に1行ずつ台詞を書く。声を付ける行の末尾に `#voice=ファイル`、止めない行には `#nowait` を付ける。表情を指定するときは、話し手と同名の立ち絵の帯を用意する。
4. 「窓の見た目…」を開き、色または画像を設定する。保存して試遊し、下見で見た台詞・表情とクリック待ちを確かめる。

## 変更と試験

`cutscene_message.gd` が台詞の検査、時刻、文字送り、一括入力を扱う。`cutscene_sample.gd` と `cutscene_clock.gd` が表示・音声・待ちを評価する。`cutscene_canvas.gd` で窓を描き、`cutscene_editor.gd` から設定する。`scenario_assets.gd` は声と窓画像を持ち運ぶ。

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| メッセージ窓の制作・編集・再生・移設 | 49 | 0 |
| 既存のクリック待ち | 17 | 0 |
| 既存の字幕編集 | 40 | 0 |
| 既存の簡易会話からのタイムライン複製 | 38 | 0 |

初回試験では、新しい台詞の表示更新で既存字幕と共通の情報が不足し、コンソールにエラーが出た。レビューでは、手で編集された極短間隔の台詞で負の待ち時刻を作れることが分かった。開始より前で待たないようにし、専用試験で確認した。修正後の試験ではエラーとリークなし。範囲検査はOK 9件、NG 0件。戦闘計算・地図の読み書きに差分がないため、照合値7本は実行対象外。

起点 `e96a3348`。枝 `codex/dialogue-message-track`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-vt-author-audit-dec05`。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_message.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_clock.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/editor_cutscene_message.gd
```
