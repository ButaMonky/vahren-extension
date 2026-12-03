# 戦略イベントと場面を複製する

## 1. まとめ

戦略の「イベントを作る」に「イベントを複製」「場面を複製」を加えた。複製をすぐに選び、会話、選択肢、演出のキーを編集できる。

## 2. 決めたこと

- イベント全体を複製すると、同じイベント内で参照していた演出は複製側の場面を読む。別イベントの演出と次章の指定は引き続き同じ行き先を使う。勢力の開始イベントの割り当ても保つ。
- 場面を複製すると、元の場面の直後に追加する。開始場面や、その場面へつながる既存の選択肢は維持する。複製を使う場合は、必要な行き先を作者が選び直す。
- 共通画像や音の素材は同じファイルを参照する。台本とキーは別々に編集できる。

## 3. 操作

1. 戦略地図から「イベントを作る」を開き、複製するイベントを選ぶ。
2. 上の「イベントを複製」でイベント全体、左の「場面を複製」で選んだ場面を複製する。
3. 複製側を編集し、「下見」で行き先を確かめてから作品を保存する。

![元の台本と複製を並べたイベント編集画面](images/event-duplicate.png)

## 4. 確認

| 確認 | 成功 | 失敗 |
|---|---:|---:|
| 1920×1080で複製ボタンを操作、分岐と参照、保存、別フォルダーでの再生 | 16 | 0 |
| 既存のイベント編集・戦略イベント・作品の検査・入れ子演出 | 71 | 0 |

コピーした作品を移し、元の画像を読めない状態でも複製したイベントを開いた。複製側だけで変更した選択肢と演出の文字を再生した。基点は `6fa391b`、作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-event-duplicate-dec03`。C++と地図の読み書きは変更範囲外。

## 5. 変更範囲の検査

```
OK  docs/codex/reports/2026-12-03_event-duplicate.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/event-duplicate.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/tests/editor_event_duplicate.gd（許可：prototypes/09_strategy/tests/editor_event_duplicate.gd）
結果：OK 4 件、NG 0 件
```
