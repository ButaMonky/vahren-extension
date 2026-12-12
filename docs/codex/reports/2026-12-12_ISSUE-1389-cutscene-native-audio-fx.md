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

## 本線取り込み後のWindows配布候補

- 本線 `200fdc13` を `51e65879` で取り込んだ。素材のデコード・PSD・帯移動の更新を含む。C++のソース、ビルドのスクリプトとプロファイルは [再ビルドCI](https://github.com/ButaMonky/vahren-extension/actions/runs/48937289010) の `ab72f351` と一致した。
- 上記CIの `native-bin` から試験済みのWindows DLLを採用。SHA-256 `21630B580967D4DC7590240AFEC5E8BA2FEECA66B613929D395FDBBC781FB7B9`。同じDLLをgit archiveで配布候補に含める。旧同梱SOの更新は対象外。
- Windows Godot 4.7.2、ヘッドレス・Dummy。旧同梱DLLは原音・左右定位15件合格。配布と同じ場所にデコーダーを置いてPATHを空にした作業コピーで、同梱デコーダーから読んだM4Aの523 Hzが1046 Hzに変わり、同時再生の950 Hzを保った。専用試験の一時派生を含む46件合格。初回の採取はデコード中の無音を含んだため、デコードが済んだ直後に採取バッファーを空にして再確認した。これは立ち上がり時間の測定ではない。
- この作業ツリーの場所 `C:/Users/Saito/.codex/worktrees/audio-fx-package/vahren-extension`。元の作業コピーの改変DLLは保全した。ローカルMinGWでも別ツリーで規定コマンド `scons platform=windows target=template_release use_mingw=yes` を使用した。配布候補は上記CI成果物。GitHub受入の結果はドラフトPRで更新する。
- 設定画面と操作は作者判断待ち。実機での試聴、配布ZIPとしての公開、Linux同梱SOの更新は未確認。

## 配布候補ZIPを展開した受入

- `3fb6cf85` から既存の配布スクリプトをWindowsのGit Bashで使用した。Godot 4.7.2公式ZIPの照合値を確認し、[クリーンWindowsで受入済みのデコーダー一式](https://github.com/ButaMonky/vahren-extension/actions/runs/48966430919) を使った。ZIP作成コマンドにはPythonのzipfile、インポートにはWindows版Godotを使った。
- `vahren-extension-3fb6cf85.zip` は138,554,366バイト、SHA-256 `664979e0779a95a8c32cf895135e650bd61ba11b19a0750c8cb399ec7ecd8613`。ZIPの整合性、必須14ファイル、DLL・音声デコーダー・対応ソース等6ファイルのSHAを確認。試験・ネイティブ元コード・ローカル音源は含まれない。
- 日本語と空白のある別フォルダーに展開し、空の利用者プロフィールで同梱Godotを使用。既定のゲームランチャーがForward+で描画され、`CutsceneAudioEffectNative` の登録を確認。非表示デスクトップを使用し、作業中の前面ウィンドウは維持。実機での操作・試聴、公衆への公開は継続。
- 展開後のPCM試験で、原音は正しい振幅のまま判定窓より約95 ms遅れて採取された。初回読み込み時の無音をPCM中に確認し、原音とエコーそれぞれの測定で、再生開始直後に採取バッファーを空にするよう直した。周波数・定位・残響・別帯の判定条件は維持。採取だけを補正しても初回の原音が短くなる回が残った。調べると、同じ時刻の帯を1本ずつ読み込んで直ちに再生していた。別の帯を読んでいる間に先の帯だけが進まないよう、同時に鳴る帯の素材を揃えてから再生するようにした。
- 別ツリーでのローカル再ビルドはWindows DLLの出力時にアクセス拒否で終了した。候補ZIPのDLLは再ビルドCIで合格した成果物を使用した。
- 追加の回帰試験では、二つ目の音源を読む時点で一つ目が再生されていないことを検査する。旧候補でこの項目が失敗し、修正後のステージではM4Aのピッチを含む47件が合格した。独立レビューで、既存キャッシュ・定位・音量・再生位置・入れ子の帯IDへの影響を照合した。
