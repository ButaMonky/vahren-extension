# ISSUE-1211 ループを設定した通常音声帯を素材より長くできるようにする

有効な素材区間を持ち明示的にループを設定した通常音声だけ、右端を素材尺より先に伸ばせる。左端、無効設定、台詞、動画、関連のない帯や停止処理、旧セーブは従来どおり。通常のドロップ・ドラッグ・ループ位置と移設後の再生を確認する。

```scope
allow: docs/codex/tasks/ISSUE-1211-loop-right-edge.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1211_audio_ends.gd
```
