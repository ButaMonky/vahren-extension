# ISSUE-2349 圧縮音声の準備待ちで別の波形を止めない

担当 2。起点 `0a83c661c905723f444f4e96a03b1b25b49f102a`（`prototypes-02-09`）、専用枝 `fixed2/2349-compressed-wave-fair-ready`。[#228 の担当登録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7862363815)、[#2349 の既報](https://github.com/ButaMonky/vahren-extension/issues/2349#issuecomment-7774460300)。

編集中のタイムラインで、MP3 または Ogg Vorbis の読み込みを待つ間、その素材を同じフレームで何度も前進させず、読み取りへ進める PCM WAV と準備済みの圧縮素材の波形を現行の処理時間内で進める。待つ素材だけになっても更新は止めず、読み込み結果を回収して未完了がなくなれば更新を止める。現役の圧縮読み込みは並列化しない。帯から外した素材は元の退役処理を使う。読み込み失敗は既存表示を維持し、別素材を待たせない。

既存の受入一葉で、PCM WAV・MP3・Ogg Vorbis の通常のピーク、読み込み中の順序、失敗後の進行、帯からの取り外しを確認する。以前の途中開始・画面の ON/OFF・再生の期待値は変更しない。読み込み中だけを隔離して既存テスト内で待たせ、解放後に通常のフレーム更新で回収できることも確認する。取り込み、再生、保存、各形式の判定・復号、ピーク計算、波形の描画式と判定のしきい値、CI 定義は対象外。#2441、#2461、#2495、#2500 と別に提出し、統合時の順序は #228 で調整する。

標準 CI と専用 `editor_cutscene_waveform` は別に報告する。専用試験は承認済み環境で旧・新の同一試験を用い、入力とピークを揃え、旧は待ち順の既知不成立だけを負対照、新は全項目・自然終了・所有退役を確認する。初画時間・Windows の出音・長尺 WAV 単体の速度改善は別計測であり、実測するまで確認済みにしない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd
allow: prototypes/09_strategy/tests/editor_cutscene_waveform.gd
```
