# 作業報告：ISSUE-2253 残像付きカットインの親絵の入場透明度

- 担当：3番。2026-12-20 JST。
- ブランチ：dot/2253-phantom-parent-wake（prototypes-02-09）。
- 仕様：docs/codex/tasks/ISSUE-2253-phantom-parent-wake.md。隔離作業ツリー、起点 b9ecddcdd1d329eb3f996fd22665fa8337f40603。
- 管理：[範囲](https://github.com/ButaMonky/vahren-extension/issues/2253#issuecomment-7880507242)、[担当](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7880507389)。PRは本報告コミット後にDraftを作成。

## 1. まとめ
既存の移植済み技1件で、残像とは別の親画像の入場透明度だけを原作相当にした。0/1/5/10/20/29/30フレームでα0/9/43/85/170/247/255。原作の確認は親更新の局所実行で、ゲーム画面そのものを比較したものではない。既存の透明度以外の画面出力や戦闘処理は変えていない。

## 2. 仕様別の結果
- 完全一致した元のref、画像名、cutin設定、厳密なvt_chain trueのみ対象。イベントキャッシュは従来キーと区別。既存のtype1、画像、3残像の条件も描画側で確認。
- 位置・残像・停止/解除・30フレーム以降の画素は不変。別ref・設定・誤型・無印は従来どおり。
- 通常戦闘の実グラフを登録して左右に自然発動させた対照でHP変動は一致。旧セーブ、DLL、配備データは変更なし。

## 3. 変更ファイル
- prototypes/09_strategy/scripts/battle_sim.gd：登録由来の目印を既存cutin eventへ渡す。
- prototypes/09_strategy/scripts/battle_cutin.gd：成立条件を満たした親画像の入場透明度だけを補正する。
- prototypes/09_strategy/tests/check_issue_2253_phantom_parent_wake.gd：合成画像と条件対照。
- 管理仕様と本報告は別コミット。

## 4. 公開関数
公開APIの追加なし。既存内部関数 _classic_cutin_number の引数 ref は省略可能。

## 5. 実行結果
- Godot 4.7.2 console --headless --audio-driver Dummy --path <strategy> --script res://tests/check_issue_2253_phantom_parent_wake.gd：PARENT_SCOPE 11/11、PARENT_DISPLAY 30/30。旧残像回帰も正常終了。
- Windows AMD/OpenGL Compatibility、実移植の画像・左右：PARENT_GPU 28/28、従来版との差が出る途中10/10。画面はEX側の同じ配置、残像、合成で、原作実測の親αへの置換比較。原作実機の出力ではない。画像・ログ中の私用パスは配布しない。
- 既存Windows DLLで実グラフを通常のBattleNative経路へ登録。自然発動左右各35 cutin event、初回被弾tick143。候補/無印は左右それぞれHP変動1,632/1,427行（各55体）が一致。手動発動の変動1,535/1,595行も各方向一致。技を装備しない対照はcutin 0、通常攻撃のHP変動278行は各方向一致。
- tools/check_scope.py：正式管理コミットを起点に、製品・試験3パス、NG 0。追加アセット、ネイティブ変更なし。

## 6. 手元確認
両側に対象を配置して元技のカットインを再生する。親画像は最初から不透明ではなく徐々に現れ、後ろの3残像と動き終わるタイミングは従来どおり。素材なしでは上のテストを実行する。

## 7. 未確認
原作ヘッドレス局所と現EXの親α以外の完全な実画面照合は対象外。自然戦闘の対照は局所のEX戦闘で、製品版のGUIを操作して全編を試した主張ではない。

## 8. 判断
残像自体・カットイン全体の演出順・勝敗時の処理は変えない。

## 9. 範囲外
既存issue全体の他のカットイン設定を解決したものではない。

## 10. コミット
- bf31954 管理仕様
- ab12938 製品・試験
- 本報告は別コミット
