# GDE GoZen（動画を変換せずに読む部品）

カットエディターの「動画ファイル」の物で、MP4 などの元の動画をそのまま読むために使う GDExtension です。
使っているのは GDE GoZen の `GoZenVideo`（コマを Y・U・V の絵として読む部品）だけで、
画面に出す処理は `scripts/strategy/cutscene_video_playback.gd` に自前で書いています。

- 元のソース：https://github.com/VoylinsGamedevJourney/gde_gozen （コミット `fa01fc6128f8a6d08162c2b5ee28501f45a44bc1`、2026-11-21）
- 中で使う FFmpeg：https://github.com/FFmpeg/FFmpeg の release/7.1（コミット `5a1f107b`）。読むだけの部品にして作っています（書き出し・ネット・外部ライブラリなし。GPL の部品は入れていません）。
- godot-cpp：https://github.com/godotengine/godot-cpp （コミット `b0e3b1e4b78a606f48d162898afb5eeda533d2a9`）
- 作り方：リポジトリの `tools/native/build_gozen.sh`（Linux か WSL で、Linux 用 .so と Windows 用 .dll の両方を作ります）。`bin/SHA256SUMS` に作った物の照合値があります。

## ライセンス
- GDE GoZen：LGPL-2.1（`LICENSE`）
- FFmpeg：LGPL-2.1 以降（`licenses/FFmpeg-COPYING.LGPLv2.1`、`licenses/FFmpeg-LICENSE.md`）
- godot-cpp：MIT（`licenses/godot-cpp-LICENSE.md`）

この部品はゲーム本体とは別の DLL（.so）なので、配布先で同じ版のソースから作り直した物に差し替えられます。
配布するときは、このフォルダーのライセンスの文書と、上のソースの場所を一緒に付けてください。

MP4（H.264）・AAC などを読む部分は、国や使い方によって特許の扱いが変わります。配布の前に確かめてください。

## 無いとき
この部品が読み込めない環境（DLL が無い、など）では、取り込み時に動画を Ogg Theora（.ogv）へ変換して、Godot 標準の再生を使います。
透過つきの動画（VP9 の透過など）も、この部品では読めないため .ogv へ変換します。
