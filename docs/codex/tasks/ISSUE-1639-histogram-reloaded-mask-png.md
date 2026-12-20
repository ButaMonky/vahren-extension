# ISSUE-1639 読み直したマスクPNGをヒストグラムに反映

- 対象 #1639 comment-7884096537 / #228 comment-7884096703。基準 aea48ed6、統合対照 e3c43103。
- 停止中の既存マスクの「PNGを選ぶ…」で、同じ外部ファイルを正常に再指定した時だけ。作者下見で確定した既存PNGを、同じ作品の開いたヒストグラムの専用画像に反映する。同寸と異寸。別Canvasとの共有がある画像や別形式は対象外。
- 新規読み取り、全Canvas再構築、再生、別素材、現用・保存・履歴を変えない。破損再指定や別パス、マスク解除は既存動作。既存の立ち絵PNG/選択肢色とも分離。
- Windowsで本人操作と同じボタンを経たFileDialog、モデル・履歴・独立再生面、ヒストグラム画素を検証する。物理入力は使わない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_1639_histogram_reloaded_mask_png.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1639-histogram-reloaded-mask-png.md
```
