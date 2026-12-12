# 作業報告　#1389 演出の音声帯にC++の音声エフェクトを接続

- 担当 Codex、2026-12-12。起点 `62e40ba8`、枝 `codex/1389-cutscene-native-audio-fx`、[ドラフトPR #1477](https://github.com/ButaMonky/vahren-extension/pull/1477)。
- 作業場所 `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。仕様 `docs/codex/tasks/ISSUE-1389-cutscene-native-audio-fx.md`。
- [#1389](https://github.com/ButaMonky/vahren-extension/issues/1389#issuecomment-7645163365)・[#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7645165728)。

## 実装

- 音声帯の任意の効果を並んだ順に保存する。既存のエコー、リバーブ、ピッチをGodotの帯専用バスで呼び、素材の読込・音量・ダッキング・左右定位には共通のプレーヤーを使う。拡張を含まない旧バイナリでは元の音と定位で再生する。
- 同じ素材時刻が連続する分割では効果の履歴を保つ。シーク・素材変更・停止時は古いバスを消音し、Godotが停止フェードを流してから解放する。
- C++はデバイスのサンプル周波数でPCMを処理する。帯専用DSPの履歴メモリに128 MiB相当の加算上限を設けた。リバーブの固定領域はリバーブ用のノードだけが持つ。
- `CutsceneAudioEffectNative.configure(effects, sample_rate)` が設定を検査し、Godotがバスに追加すると帯ごとのインスタンスを生成する。

## 検証

- CIのWindows再ビルドDLLを使い、Godot 4.7.2、隔離プロフィール、ヘッドレス・Dummyで実PCMを検査した。エコーと定位、ドライの別帯、連続分割、素材切り替え、リバーブ、ピッチ、停止、保存・再読込・移設を確認。
- 修正前は鳴っている帯から無音区間へのシーク後、エコーのピークが0.08039に達した。停止フェードを古い消音バスへ隔離すると同じ試験に合格。専用45項目合格、標準エラーなし。プレーヤーと一時バスの回収も確認した。
- C++単体で50 ms・100 msのエコー、残響交換後の無音、440→880 Hz、同じ入出力フレーム数を確認。192 kHzでエコー16個のグラフを二つ要求すると2個目を拒み、解放後は再利用できた。独立レビューで指摘された履歴メモリの上限を反映した。
- 旧DLLでは原音と左右定位の15項目が合格。再ビルド試験だけが要求する厳格モードでは、旧DLLが想定どおりクラス未登録で失敗した。
- 既存の定位25項目、壊れた演出音声26項目、選択肢25項目に合格。
- CIの縮小SDKに `AudioFrame` を含め、Linux .so／Windows DLLのビルドと両OSの照合値7本が通過。[CI実行](https://github.com/ButaMonky/vahren-extension/actions/runs/48936359437)
- 試験に使ったCI版Windows DLLのSHA-256は `8F00612C7D51936E7FA51414006D2AB61E6F299D91430D5075A880B2151283DF`。ローカルの確認にはSDK 4.5 `27d9dd23`、SCons 4.11.1 を使用し、native ディレクトリで `scons platform=windows target=template_release use_mingw=yes` を実行。

## 残り

- 設定パネルと操作は作者が決める。実機で聴く下見と、通常戦闘画面からの表示・音声の照合は未確認。
- 旧Linux同梱SOの更新はこの枝の範囲外。組み直したDLL・SOでは専用試験を必須とする経路をCIに加えた。
