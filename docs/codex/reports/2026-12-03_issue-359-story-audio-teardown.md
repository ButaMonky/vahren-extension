# #359 戦略演出の外部音声試験

## 1. まとめ

外部音声の割り当て、下見での差し替え、通常の戦略演出で使った再生部品を記録し、音声サーバーが解放してから試験を終えるようにした。判定が待つのは試験の終了時だけ。

## 2. 原因

#285 の対照実行では、同じ頭なし条件で変更前と変更後を各9回試した。全回で既存の12判定が合格し、両方の9回目に終了時だけ `2 ObjectDB instances were leaked at exit` が出た。停止とノード解放の直後に試験が終了し、再生部品の解放が間に合わなかった。PR #353 と同じ方法で、音声の参照を持たずにインスタンス番号が消えたことを確かめる。1.5秒で解放されなければ失敗にする。

## 3. 確認

基点 `9a393f3aadf344a5fe0b89b068b29f2c0388ad5b`、作業先 `%LOCALAPPDATA%/Temp/vahren-story-audio-teardown-359-dec03`。

`tools/run_tests.ps1 -Tests @('check_story_external_audio')` は成功12、失敗0、終了コード0で、終了時の警告なし。既存の判定はすべて維持した。

```text
OK  docs/codex/reports/2026-12-03_issue-359-story-audio-teardown.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/check_story_external_audio.gd（許可：prototypes/09_strategy/tests/check_story_external_audio.gd）
結果：OK 2 件、NG 0 件
```
