# #1646 比較9：親のX平行移動がある立ち絵を編集下見で動かす（限定案）

#1563。#228 の[作者承認・担当登録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7794151300)。起点 `44f7033f10638d52c7948a54635821f9a7cdae4f`、Dot 4番、独立枝 `dot/1646-group-portrait-drag`。実機の完全再現やグループ制御全体の完了を意味しない。

## 動作
- 停止中の統合編集下見・既定カメラ、通常の画像立ち絵が1件選択され、対象レイヤーと時刻に効く親が1件だけ、親の変形がX平行移動だけである場合の、左ボタンで絵の本体をつかむ通常ドラッグ。表示倍率50%/100%でも同じ舞台距離は同じ座標差。画面に出る位置・選択と、立ち絵の元の位置は別に扱う。親の影響が既に掛かった表示位置をそのまま保存しない。
- 補正するのはXだけとし、既存の固定Xまたは現在時刻の既存Xキーへ書く。斜め入力のYは既存のY編集経路に任せ、横だけならYとYキーを一切変えない。値の比較は同じ座標系で行い、押してから移動が始まるまで時刻と表示が変わらない場合に、移動開始時点で適用条件と基準を固定する。親と隣接キー、素材・置換の指定、他言語データ、台詞Cueと目印・待ち秒数・再生時刻、ほかの帯、画面の命中・アンカーを保持。Undo 1回で作品・選択・時刻・dirtyを復元し、既存のやり直し動作を維持。
- 範囲外・親無効・親なし・X=0、鍵や非表示、短距離のクリック、縦だけ、当該時刻にキーがない（自動キーのON/OFFいずれも既存経路）、レイヤー指定がなく非表示帯のある旧作品、キーボード、Alt／回転／拡大・複数選択、別窓、回転や入れ子の親、時間再割当や参照／カメラ・別再生・ゲーム本編は既存どおり。親X/Y軸回転描画、音声グループ／音量・左右バランス、フレームバッファ、保存形式は対象外。
- Guideからは本体移動・単一対象を表す読取専用の状態だけを得る。既存の値変更Signalの宣言・契約、位置を使う描画と当たり、時間・再生の共通経路は変更しない。Editorの対象分岐だけで、既存履歴とキー書戻しを再利用。親の範囲、変換、時計や参照処理を別実装で複製しない。必要な条件を既存読取APIで厳密に識別できなければ停止し、Sample変更をこの範囲で行わない。

## 受け入れ
1. 原本は変更せず、候補専用治具で実際のViewportへ押下・移動・解放を送る。本体が命中し入力が入ったこと、実際の倍率、保存する生X、次にサンプルされた世界Xを別々に観測する。親±100、固定/現キー、50%/100%、親なし・0・範囲外・短距離・キーなしを照合し、別窓、非表示帯がある旧作品、自動キー新設（同点の解放通知まで）、押下後に画面位置を変えず時刻だけ進めた場合では既存経路を保つ。親±40と同方向に舞台±40を1回で移動し、Yだけの対照と斜め入力でX以外の動きが変わらない対照も取る。親 ±100 の観測例は +100側の生X1100→正1000、世界+140→正+40。−100側は生820→正920、世界−140→正−40。全件の過去不具合の規格化はしない。
2. 単発・複数回移動・同点リリースで結果が同じ。横だけなら対象X以外はシーン全体の深い比較で等しい。斜めのYは親なしの従来処理との対照で照合する。Xキーの時刻/補間/隣接キー、マーカー/台詞Cue、目印「合図」とクリック待ち、選択・履歴位置・dirty・Undo、対象外の入力を検証。Redoと描画には手を入れない。AviUtl2の操作やゲーム性能と比較したとは報告しない。
3. 既存の `editor_cutscene_object_guide`、`editor_issue_1563_object_switches`、`check_cutscene_clock`、`editor_issue_1171_preview_toggle_wait` を変更せず関連部を回帰。描画と試験の関係、合成入力と物理入力、実際に確認した寸法を分ける。担当解放・新本線・範囲検査・第三者査読・CI後にPR提出。製品合否を不明な構文/入力/終了エラーで代用しない。

```scope
allow: docs/codex/tasks/ISSUE-1646-group-portrait-drag.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_group_portrait_drag.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1646-group-portrait-drag.md
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
```
