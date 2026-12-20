# #2349：WAV波形を隠している間は概要解析を進めない

正式起点 `667c79cb5d1133508a78e87f2f018cc8ca5d4993`。[担当範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7843684300)。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_wav_overview_pause_hidden.gd
allow: docs/codex/reports/2026-12-18_ISSUE-2349-pause-hidden-wav-overview.md
```

## 挙動

タイムラインの波形表示をOFFにしている間は、準備済みのWAVの概要解析を追加で進めない。ONに戻したら、同じ帯と音声の概要解析を停止時点から再開する。精密波形の終了済みデータの回収、変更前の読み取り終了、WAVの取り込みおよび再生・停止、MP3/Ogg、取り込み上限は変更しない。

## 検証

同じ2秒・120秒・175秒の合成PCM WAVを通常のドロップ入口から読み、既存メニューで再生と停止を行う。長いWAVでOFF中の概要進行が0、ON後は同じ解析状態で進むことを確認する。旧版で3項目成功、OFF中の進行だけ意図不成立、新版で全4項目を確認する。公式Godotのヘッドレス・Dummyおよび独立プロファイルで採点し、表示までの秒数、物理音、実際の読取回数とは区別する。既存WAV等の関連回帰を別に確認する。
