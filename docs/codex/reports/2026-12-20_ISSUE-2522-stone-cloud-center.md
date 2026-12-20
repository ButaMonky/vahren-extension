# 作業報告：ISSUE-2522 賢者の石の雲の描画中心

- 作業：3番。2026-12-20 JST。
- ブランチ：dot/2522-stone-cloud-center（prototypes-02-09 宛）。
- 仕様：docs/codex/tasks/ISSUE-2522-stone-cloud-center.md。隔離ツリー、起点 9a693817d2a595fbe3bd0b07558a021c5ddb4c66。
- 管理：[範囲](https://github.com/ButaMonky/vahren-extension/issues/2522#issuecomment-7880741594)、[担当](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7880741714)。報告の後にDraftを作成。

## 1. まとめ
賢者の石6属性の雲について、既定チップの画像矩形中央に寄せる5pxの表示補正を入れた。弾の位置、移動、高度、HP、合成や線形補間はそのまま。原作で確認した根拠は画像矩形との相対関係で、同一座標の原作実機画面が得られたわけではない。

## 2. 仕様別の結果
- 6完全ref、形状、画像だけを対象に既存の見た目用情報を登録。光だけは既存vt_draw厳密true、他の5種は従来どおり未指定。Native用辞書の作成・登録は変更なし。
- 所有者厳密一致、32×32のhtnと足16,30、既定描画寸法だけ。所有者なし・別種、別のチップや画像、別技、誤型のままでは以前の表示を維持。
- 既存の弾座標・高さから一定の相対位置だけ差し引く。移動中の発生位置のずれを所有者座標への強制追随で埋めない。

## 3. 変更ファイル
- prototypes/09_strategy/scripts/battle_sim.gd：6参照に限って描画専用の識別情報を登録。
- prototypes/09_strategy/scripts/battle_view.gd：対象の描画中心に既有のチップ中央との差だけを反映。
- prototypes/09_strategy/tests/check_issue_2522_stone_cloud_center.gd：素材なし回帰。
- 管理仕様と報告は別コミット。配備内容、画像、DLLなし。

## 4. 公開関数
追加・変更なし。見た目用の内部判定と補正のみ。

## 5. 実行結果
- Godot 4.7.2 console --headless --audio-driver Dummy --path <strategy> --script res://tests/check_issue_2522_stone_cloud_center.gd：STONE_SCOPE 84/84。
- Windows AMD/OpenGL Compatibility、6属性の実素材・通常戦闘由来の弾描画行を標準弾レイヤーで比較：STONE_GPU_CANDIDATE 18/18。弾のXY・高度・色・実画像・補間を固定し輪郭サイズ同じまま垂直5px差、誤所有者/誤chipは従来画素。原作のゲーム画面を撮影した比較ではない。
- 実移植6属性×平地/移動・段差の12条件・計1,680行。元と追加後で弾位置・持ち主・高さ入力・形状が一致し、戦闘時系列（弾・HPを含む）のハッシュも各条件一致。
- 原作0.67局所：画像矩形と親参照9/9、通常追随18/18、頂点4/4。ルックアップや周辺管理の一部は試験用入力。原作の絶対位置や全プレイ比較は未実施。
- 正式仕様基点のscopeで製品/試験3パス、NG 0。git diff --check 指摘なし。

## 6. 手元確認
該当する6属性の賢者の石を召喚した戦闘を平地と段差で確認する。雲は同じ軌跡・色・透明度・発火を保ち、表示だけ少し上がる。素材なしなら上のテストを動かす。

## 7. 未確認
原作の絶対画面座標と地形、製品GUIでの全ゲームを原作実機と比較したものではない。

## 8. 判断
線形補間、色・発光、当たり判定、原作/EXの地形座標設計、保存互換は変更しない。

## 9. 範囲外
他の雲、他の使用者、別画像への広げ方は未確定。

## 10. コミット
- 85134c66 管理仕様
- edab4d19 製品/試験
- 05162a3e 試験の末尾空行
- 本報告は別コミット
