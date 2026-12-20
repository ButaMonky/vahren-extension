# ISSUE-1650: 通常図形の映像フェードで明示OFFの付加を数えない

[担当・範囲の承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7819315768)。提出起点 `6d685fae78d387462a5ef7d1ea0866c99f90ebc9`（[起点追補](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7824213208)）、枝 `dot/1650-preview-fade-ignore-disabled-effects`。従来の[映像フェード](ISSUE-1650-preview-visual-fade.md)は複数付加を対象外としており、この仕様は編集下見を限定的に広げる。 先行実測は b0a7b199 と f81a819f。#2414 統合後の差分投影であり、動作範囲に追加はない。既存の発光・別合成の除外や #2415 との接続は変更しない。

## 動作

通常図形の一つの帯に、従来適用できる映像フェードが有効な状態でちょうど一件あり、ほかの付加がすべて明示OFFなら、既存のフェード単独と同じ不透明度にする。並び順は問わない。OFFの設定・登録順・履歴・素材を削除しない。有効な付加が0件、有効な別種だけ、同種・異種にかかわらず有効2件以上、不正なデータは従来のままとする。図形以外への既存の単独フェードの範囲はそのままにし、複数付加に拡張しない。

変更は既存 `cutscene_preview_fade.gd` の選択に限る。イン・アウトの秒数と不透明度の係数、既存の描画と対象判定、停止時の差分判定、成分色・素材α・他帯・入力と保存・編集以外の再生を変えない。付加同士を順に合成する機能、Pair構成、Canvas・Guide、ゲーム、実AviUtl2比較はこの仕様に含めない。

## 確認

同一の実Editor試験で、フェード単独、明示OFFとその逆順、別効果ON、有効0・別種のみ・有効フェード2件、Undo/Redo、変更しない字幕、既存カラーと帯、描画面数を対照にする。不正入力は試験用の採時姿勢にだけ渡し、保存しない。既存フェード試験を別に確認する。論理の不透明度と実GPU上の画素は区別し、取り込みには独立査読と最新CIを要する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_fade.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_fade_ignore_disabled_effects.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1650-preview-fade-ignore-disabled-effects.md
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
deny: prototypes/09_strategy/tests/editor_issue_1650_preview_visual_fade.gd
```
