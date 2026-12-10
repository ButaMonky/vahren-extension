# #665　音源が終わる位置から字幕を確認する

起点 `0f6579adbcf9d66c763777df1df574ddf02df229`、作業枝 `codex/a07-audio-source-end`。

1. 演出で音声の帯を選んで「素材と時間」を開く。「音源の終わり」に、素材の開始位置や分割を反映した場面内の秒数が表示される。
2. 「音源の終わりへ」を押すと、再生を一時停止し、同じ帯を選んだまま音源の終点へ移る。拡大率を保ち、画面外なら終点が見える位置までタイムラインを動かす。残っている字幕や隣の帯の位置を確認できる。
3. 音源の終点が帯の範囲外にある場合と、音源を開けない場合は、それぞれの理由を表示する。音声や字幕の時間調整には従来の数値欄を使う。

![音源の終わり5.250秒で止めた演出画面。右に選択中の音声帯の終了情報、下に字幕が続く時間軸](images/2026-12-04_issue-665-audio-source-end.png)

## 検証

4秒のWAVを素材の0.75秒から場面の2秒で使い、音源が5.25秒で尽きても字幕が5.8秒まで残る例を用意した。選んだ帯を分割しても終点は5.25秒。MP3も再生側と共有する素材の長さで移動できた。再生中の音量50％、移動による一時停止、データと編集履歴の保持、音声の開始位置を入力し直したときの表示を照合した。

作品を書き出した後で元の制作画面を閉じ、元の素材フォルダーを退避した。移設先を新しい制作画面で開き、同梱した音声の再生と字幕の位置を確認した。

| Godot 4.7.2、Windows | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用試験、ヘッドレス | 23 | 0 |
| 専用試験、OpenGL互換描画1920×1080、画面保存込み | 24 | 0 |
| 既存の外部音声、音量、時間検査、帯分割 | 96 | 0 |

専用試験は `--path prototypes/09_strategy --script res://tests/editor_audio_source_end.gd`。修正前は音声の終点へ移る操作がなく1件失敗した。クリック待ちと会話の窓は関連する会話仕様 #626 の作業範囲。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_audio_source_end.gd
allow: docs/codex/reports/2026-12-04_issue-665-audio-source-end.md
allow: docs/codex/reports/images/2026-12-04_issue-665-audio-source-end.png
```
