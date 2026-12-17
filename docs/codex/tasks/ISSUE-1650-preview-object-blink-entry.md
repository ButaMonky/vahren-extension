# ISSUE-1650: 「点滅して登場」を編集中の下見で反映する

[担当・範囲の承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7818960022)。[全画面型の追補](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7819992765)。起点 `b0a7b19954ee64c778f09bbc9135522ac7b44c12`、枝 `dot/1650-preview-object-blink-entry`。[先行の通常「点滅」](https://github.com/ButaMonky/vahren-extension/pull/2400)とは別の付加。

## 動作と対象

- 既に追加・保存できる「点滅して登場」を、編集中の親画面の通常図形・静止PNGの帯に限り反映する。単独で有効なこの付加だけを持つ通常の帯とし、付加が複数並ぶ帯、分割帯・別の時計、既存の通常外の素材や合成は従来のまま。別の帯の通常「点滅」、フェード等を上書きしない。
- 図形の型が全画面の「背景」の場合は、新しい「点滅して登場」だけ対象外とする。通常の「点滅」は「背景」にも従来どおりかかる。既存の対象判定全体を変更しない。
- 帯の先頭から指定した登場時間（0.1～5秒）の間、EXの編集タイムラインと同じ秒あたり60コマに換算して、表示／非表示を決める。「点滅間隔」1～5コマと、「点滅間隔を一定にする」のオン（一定）・オフ（段階的に変わる、既定）を読む。時間0と負値（退出）、登場時間が終わった時刻以降は従来のまま。途中のシークや同じ時刻への戻りでも同じ結果になる。
- 消灯中だけ、その下見に使う帯の不透明度を0にする。点灯中は元の帯の不透明度・素材の色と透明度・描画位置を維持し、表示用の面や描画を追加しない。カメラ・グループ・フレームバッファ・子画面・待ちや特殊な時計に適用しない。作品の保存形式・値・時刻・音・ゲーム再生・既定UIは変更しない。
- 既存 `cutscene_preview_object_blink.gd` の別名分岐だけを足す。通常「点滅」の式と入口の保護、既存のCanvas・Guide・描画材質・その他のファイルは変更しない。AviUtl2 2.1.21a 同梱資料は数値期待の比較に使うが、Luaそのものを移植・配布せず、実AviUtl2の見た目と一致したとは主張しない。

## 確認

実Editorからメニューで付加し、静止PNG／図形を使って、両周期設定の消灯・点灯・終了境界・逆シークを同じ試験で比較する。値・既定・Undo/Redo、元素材の透明穴と部分透明、別帯の通常「点滅」と、同一帯に重ねた場合の既存範囲外を対照にする。無効・時間0・負値・分割・待ち・子画面、停止中の再描画数、既存点滅無引数を確認する。画面なしで採点する姿勢・素材値と実GPUで読む画素は別に扱う。実機・ゲーム・実FPSは別途検証する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_object_blink.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_object_blink_entry.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1650-preview-object-blink-entry.md
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/tests/editor_issue_1650_preview_object_blink_drawing.gd
deny: prototypes/09_strategy/shaders/**
```
