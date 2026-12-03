# #488 物・ユニットのコマ送りと演出の時間軸

| 対象 | 調査の条件 |
| --- | --- |
| 製品の起点 | `e4214b4066f2b4c52267ec501306213a1e0454ec`。#503まで。進行中の #492 による帯のポインター操作は対象外。 |
| 作品と仕様 | [#488](https://github.com/ButaMonky/vahren-extension/issues/488)、[企画 #44](https://github.com/ButaMonky/vahren-extension/issues/44)、[制作機能一覧 #239](https://github.com/ButaMonky/vahren-extension/issues/239)。案Eの4点は #488 の記載を基準に照合。 |
| 報告の範囲 | この文書だけ。作業枝 `codex/audit-animation-timeline-unification`。作業先 `C:/Users/Saito/.codex/worktrees/vahren-motion-unification-488/vahren-authoring-roundtrip-dec03`。 |

## 今の画面でできること

| 入口 | 今できること | 共通の操作に向けた不足 |
| --- | --- | --- |
| 素材 → コマ送りの絵／物を作る → ふだんの動き | 連番PNGか横一列のPNGを読み、物に素材IDを割り当てて地図でループ。Pixelorama拡張はコマごとの時間を `durations_ms`、名前付きの区間を `tags` として保存する。地図のループはこれらを評価し、配置ごとに開始位置を少しずらす。 | 素材画面の設定はコマ数と毎秒のコマ数。コマごとの時間、区間名、再生線を使う下見、物側で区間を選ぶ欄がない。物の「壊れる動き」は実戦で固定FPS。 [素材設定](../../../prototypes/09_strategy/scripts/editor/tool_assets.gd#L505)・[物への割当](../../../prototypes/09_strategy/scripts/editor/object_maker.gd#L558)・[コマの計算](../../../prototypes/09_strategy/scripts/map_anim_clip.gd#L27)・[地図の再生](../../../prototypes/09_strategy/scripts/battle_view.gd#L1429)・[破壊](../../../prototypes/09_strategy/scripts/battle_view.gd#L1950)・[Pixelorama拡張](../../../tools/pixelorama_extension/VahrenExport/exporter.gd#L103) |
| ギミック → コマ送りの絵 → コマ表 | コマの絵を見ながら並べ替える。コマを選ぶと地図の再生位置が移る。再生方法、道筋と点ごとの曲線を設定できる。 | 並べ替えはギミックの帯だけに保存。選んだ素材IDを使っても、帯の `fps` と独自の並びで再生するため、素材の個別時間・タグは引き継がない。 [コマ表](../../../prototypes/09_strategy/scripts/editor/gimmick_frame_sheet.gd#L176)・[コマと道筋](../../../prototypes/09_strategy/scripts/editor/animation_dialog.gd#L76)・[再生計算](../../../prototypes/09_strategy/scripts/gimmick_view.gd#L665) |
| イベントを作る → 演出 | 「帯」「項目のキー」「コマ表」を切替可能。「コマ表」は時刻・項目・値・補間の一覧。立ち絵の横位置・回転・表情を独立して編集し、動きファイルのクリップを再生できる。 | 立ち絵の絵は静止画、または `motion.json` による骨付きの動き。素材の `anims` を直接選ぶ入口と、絵のコマを並べる欄がない。粒子の連番はすでに利用でき、粒の寿命に従って動く。 [トラック種類](../../../prototypes/09_strategy/scripts/strategy/cutscene_sample.gd#L79)・[コマ表](../../../prototypes/09_strategy/scripts/strategy/cutscene_editor.gd#L1666)・[立ち絵の描画](../../../prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd#L1535)・[粒子の連番](../../../prototypes/09_strategy/scripts/strategy/cutscene_editor.gd#L3154) |
| ボーン・動き／ユニット制作 | 骨の項目ごとのキー、曲線、向き、クリップを編集。兵種には動きファイルを割り当て、実戦で待機・歩きなどに使える。「シート書き出し…」で既存のコマ送り素材にして、物のふだんの動きにも割り当てられる。 | 現在の兵種の画像と骨付きの動きに加え、素材の名前付きコマ区間を待機・歩き・攻撃へ割り当てる画面と実戦の接続が必要。シートへの書き出しは完成した絵を出すため、骨や元の曲線はシートから再編集できない。 [兵種の割当](../../../prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd#L226)・[実戦の動き](../../../prototypes/09_strategy/scripts/rig_battle_view.gd#L207)・[シート書き出しの報告](2026-12-03_motion-sprite-atlas-export.md) |

## 案Eの4点

| 項目 | 今の実装 | 次の設計案 |
| --- | --- | --- |
| キーの時刻の基準 | 演出画面は演出の頭からの秒を表示し、各項目のキーは帯の基準 `key_start` または開始の秒からの相対値を保存。帯の分割でも基準を保つ。コマ素材は個々の表示時間、骨のキーはクリップ頭からの秒。 [演出の基準](../../../prototypes/09_strategy/scripts/strategy/cutscene_sample.gd#L125)・[骨の時間](../../../prototypes/09_strategy/scripts/motion_rig.gd#L692) | 再生線は表示中の編集対象の秒を共用し、素材のキーと絵の区間は素材先頭からの秒で編集。元の `durations_ms`・タグの両端の番号を保ち、画面で表示開始と終了に直す。見た目の数値は項目ごとにイージング、絵の切り替えは瞬時。 |
| 置き場所 | コマ素材は世界の `library.json.anims` とPNG。骨付きは独立した `motion.json`。演出はシナリオ内の場面のデータで、他の場面を参照できる。 [コマ素材の読込](../../../prototypes/09_strategy/scripts/library.gd#L111)・[作品の素材・参照](../../../prototypes/09_strategy/scripts/strategy/scenario_assets.gd) | 素材ライブラリの同じ動きIDを物・演出から選ぶ。作品を書き出すとき、必要な登録とPNGを同梱して参照先を合わせる。作者が共有素材の変更を明示し、個別の変形はコピーを作って選べるようにする。 |
| 座標の単位 | 演出は1920×1080の論理ピクセル。絵と骨の支点も画像側のピクセル。配置は地図のマスと高さ、表示時に視点ごとに投影する。戦場に固定した粒子には地点・マスの指定がある。 [舞台](../../../prototypes/09_strategy/scripts/strategy/cutscene_sample.gd#L115)・[地図投影](../../../prototypes/09_strategy/scripts/battle_view.gd#L1727)・[戦場の地点](2026-12-04_issue-262-particle-spaces.md) | コマ素材の基準は画像の足元ピクセル。舞台の帯には論理ピクセル、戦場の配置欄にはマス・高さを明記。真上と斜めは同じ地図上の点を別に投影する。 |
| 部品の種類 | 演出に背景・立ち絵・字幕・カメラ・音・粒子・画面効果・入れ子の演出。ギミックのスプライトは地図上の道筋を持つ。骨付きクリップには固有の描画と実戦再生がある。 [演出の種類](../../../prototypes/09_strategy/scripts/strategy/cutscene_sample.gd#L79)・[ギミックの道筋](../../../prototypes/09_strategy/scripts/gimmick_view.gd#L678) | まず「コマ送りの絵」を共通操作の1種類として追加。現在の立ち絵・骨付きの入口を維持する。地形・足場・当たり判定はギミックの項目として時間軸で合わせ、技のルールは技の定義で扱う。 |

## 次に決めること

1. 「物を作る」と演出の両方から同じコマ素材を開く形でよいか。最初は「物を作る」の「ふだんの動き」と「素材」の両方から、再生線・帯・絵のコマ表を持つ同じ窓へ入り、編集済み素材を演出に1本置ける形を勧める。
2. 同じ旗を10本置いた地図で、1本だけ違う揺れにする操作は「複製して割り当て」でよいか。既存の配置ごとの位相ずれは地図で維持し、制作中の素材の下見は同じ時刻なら同じ絵にする。
3. 兵種で最初に割り当てる区間は「待機・歩き・攻撃」でよいか。左右の向きは既存の兵種と骨で経路が違うため、コマ素材の向きと攻撃開始の同期は別の受け入れ試験で決める。

最初の合格条件は、長さの違う3コマと一つの区間名を画面で保存し、再生線を前後に動かしたときに同じ絵へ戻ること。物に割り当てて地図と通常戦闘でコマを照合し、移設先で同じIDのPNGを読めること。演出に同じ素材を置いて横位置のキーを変え、コマごとの時間を保持すること。既存素材の見た目を変える可能性がある破壊とギミックの時間ルール変更は後続で扱う。

## 現行画面で確かめる

1. 「素材」で連番PNGを取り込み、コマ数と「1秒のコマ」を確認する。「物を作る」で同じ素材を「ふだんの動き」に割り当て、地図に置く。
2. 「ギミック」で「コマ送りの絵」を追加し、素材を選ぶ。「コマと道筋を編集…」で動く場所を選ぶ。下の「コマ表」で絵を押し、地図と再生位置を確かめる。
3. 「イベントを作る」で立ち絵の横位置にキーを足し、下の「コマ表」を開く。行からその時刻へ移り、右の値と補間を確認する。

## 確認の条件

WindowsのGodot 4.7.2で基点のプロジェクトを一時フォルダーへ複製し、試験ごとのプロフィールで下記をヘッドレス実行。素材と画面の入力・状態を確認し、画素と操作時間は計測していない。ログは `%TEMP%/vahren-488-audit-suite-dec04`。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 連番PNGの取込・既存シート・再読込 `editor_png_animation` | 5 | 0 |
| コマ時間・区間・物のふだんの動き `editor_object_loop_anim` | 10 | 0 |
| 演出の時刻と補間 `check_cutscene_sample` | 9 | 0 |
| 演出のキー選択・編集・再読込・巻き戻し `editor_cutscene_key_tools` | 26 | 0 |
| シート書き出しの枠と時刻 `check_motion_sprite_atlas` | 8 | 0 |
| 変更範囲 | 1 | 0 |

この調査ではGPU・画面ポインター、Pixelorama本体、書き出した作品の実戦、#492の帯操作は新規実行していない。画面付きの根拠は [既存のアトラス書き出し](2026-12-03_motion-sprite-atlas-export.md)、[演出の3表示](2026-12-03_story-timeline-views.md)、[地図のギミック](2026-12-03_map-events.md) を参照。コマ送り素材を演出と物で一つの操作から作り、移設先で再生する通し経路は今後の実装範囲。
