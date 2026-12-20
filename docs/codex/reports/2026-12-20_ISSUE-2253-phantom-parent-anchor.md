# 作業報告：ISSUE-2253 残像付きカットインの親画像の入場位置

- 担当：3番。2026-12-20 JST。
- ブランチ：dot/2253-phantom-parent-anchor（prototypes-02-09 宛）。
- 仕様：docs/codex/tasks/ISSUE-2253-phantom-parent-anchor.md。隔離作業ツリー、起点 c2d4e61c12f61894f4525019474aad456213dc81。
- 管理：[範囲](https://github.com/ButaMonky/vahren-extension/issues/2253#issuecomment-7880611590)、[担当](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7880611725)。PRは報告コミット後にDraftを作成。

## 1. まとめ
#2607で透明度を直した技1件に限り、親絵の入場位置を原作の局所実行で確認したアンカーに合わせた。親絵の透明度、残像の位置やフェード、退場・停止時間、HPは変えない。原作全画面や他の技の仕様は対象外。

## 2. 仕様別の結果
- 既存の厳密な元技イベント印のみを利用。左右の親入場位置をアンカーに固定し、元のfrom/toは残像へ従来のまま渡る。
- 左右とも比較した入場中の画素差が解消。f18以降は従来出力と同一。停止解除はEXのf74を維持。
- 通常戦闘の自然発動、映像イベント、HPの試験は一致。

## 3. 変更ファイル
- prototypes/09_strategy/scripts/battle_cutin.gd：表示対象の親絵の入場座標のみ。
- prototypes/09_strategy/tests/check_issue_2253_phantom_parent_wake.gd：位置の対照と既存α・残像・停止確認。
- 管理仕様と報告は別コミット。画像・配備データ・DLLなし。

## 4. 公開関数
追加・変更なし。すでに検証済みの厳密なcutinイベントの条件を再利用。

## 5. 実行結果
- Godot 4.7.2 console --headless --audio-driver Dummy --path <strategy> --script res://tests/check_issue_2253_phantom_parent_wake.gd：PARENT_SCOPE 11/11、PARENT_DISPLAY 30/30。
- Windows AMD/OpenGL Compatibility、実移植の画像で左右17/17ずつ。入場時の左右f1/5/10/17は旧版と差が出る陽性対照で、原作局所のアンカーを与えた対照との差は0。f18/20/29/30/35/41/43/48/55/59/60/73/74では本線との画素差は0。描画ホストは非表示、原作全画面実機との比較ではない。
- 実グラフの左右自然発動を、表示修正有無と従来ログに対照。手動発動なしで各側35 cutin event、HP変動1,632/1,427行は修正前と完全一致。通常BattleNative経路の確認で、全編の再開後プレイを撮影したものではない。
- tools/check_scope.py は管理コミットを起点に製品/試験2パス、NG 0。git diff --check に指摘なし。

## 6. 手元確認
対象の通常発動で、カットイン親絵は横移動せず指定側から徐々に不透明になる。残像の横移動、停止時間、親絵の退場は従来と同じ。素材がなくても上の合成テストで確認できる。

## 7. 未確認
原作の全画面実機/戦闘再開そのものは未確認。原作実命令の退場/解除タイミングは別件。

## 8. 判断
退場・停止解除の固定短縮や共通処理の変更は行わない。

## 9. 範囲外
他のカットイン、原作実機の未確認範囲、旧セーブ、実配備データは対象外。

## 10. コミット
- f925bbe 管理仕様
- 82c9e98 製品・試験
- 本報告は別コミット
