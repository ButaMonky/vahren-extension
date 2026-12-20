# ISSUE-1211 通常の環境音の帯を任意で終端までループする

環境音の開始と終了を既存のカットシーンタイムラインに従わせ、通常音声のクリップだけ「帯の終端まで繰り返す」を選べる。素材尺を過ぎたら指定した開始オフセットへ戻り、停止・シーク・プレビュー・通常再生で同じ時刻になる。未設定、会話音、同期・待機用音、動画、子配置のミュートは従来どおり。素材欠落や範囲外のオフセットは無理にループしない。既存データの移行、旧セーブ、配備データや現用環境は対象外。

```scope
allow: docs/codex/tasks/ISSUE-1211-cinematic-audio-loop.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1211_audio_ends.gd
```
