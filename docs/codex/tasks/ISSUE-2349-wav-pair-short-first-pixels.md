# ISSUE-2349 長いWAVの後ろに置いた短いWAVの先頭波形

- [Issue](https://github.com/ButaMonky/vahren-extension/issues/2349#issuecomment-7882854295) / [担当台帳](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7882854090)。検証基準 `50495976`。
- 既存の純PCM16 2ファイル同時取り込みで、30秒以上の先頭WAVと5秒以下の後続WAVがそれぞれ別の音源で、後者の再生資源が既にある場合だけ。後続の帯が先頭から可視で、先頭WAVが初描画に必要な最初の部分を解析してから、後続の最初の約0.5秒を同じフレームの既存予算内で進める。
- 先行分はフレーム当たり最大目安480µs、全体1600µsの既存打ち切りを維持。波形読取の1ブロックは既存どおり分割しない。処理が済むかUndo・削除・別場面で対象が消えれば先行専用の参照を離す。
- 再生の資源と音量、圧縮音源、波形OFF、短WAV単体、短→長順、PCMの最終ピーク、既存履歴を保つ。新規スレッド・設定・保存・現用版は変更しない。
- 専用試験はWindowsの作者タイムラインに素材なしのPCMを用意し、通常dropから実画素・PCM・全1024列・Undo/Redoを確認。元の挙動は `-- --baseline` で赤を再現し、その場合の終了1は期待どおり。既存のMP3混在試験は別に照合。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_2349_wav_pair_short_first_pixels.gd
allow: docs/codex/reports/2026-12-20_ISSUE-2349-wav-pair-short-first-pixels.md
```
