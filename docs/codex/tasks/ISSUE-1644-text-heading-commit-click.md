# #1644 通常テキストのX区間入力から同じ見出しを1回で折りたたむ

通常の単独テキストのX直線区間の既存の左右欄を直接編集中、同じ帯の「テキスト」見出しをマウスで押して解放したときだけ、従来の直接入力確定と同じ見出しの開閉を1回の操作で両立させる。確定値、元の時間・区間・帯、Undo/Redo及び通常のボタンの押下と解放の条件は変えない。更新を待った場合も、押下と同じ入力機器から受けた通常の左解放だけを折りたたみに使い、内部解放や別機器からの解放を代わりに使わない。同一機器の通常エミュレーション入力は従来どおり。押したまま外へ移動して解放、途中の対象・時刻変更、ESC、別の見出し、数値編集中でない場合、同値、無効式、先にEnterで確定する場合は既存経路を維持する。固定のX/Y Tab、図形のX左右の連続入力、一般の再構築、共有TrackBar、保存形式、プレビュー／ゲーム本編は対象外。Windowsの物理入力やAviUtl2互換は別検証。

1920×1080・1366×768で同じテキストと別帯を置き、各端点だけが1回確定すること、最初の有効クリックで同じ見出しだけが閉じること、Undo/Redo、別帯・時刻・別操作の保持を同一試験で確認する。既存 #1643 の区間左右回帰を実施する。管理 #228 c7805753819、作業枝 `dot/1644-text-heading-commit-click`。

```scope
allow: docs/codex/tasks/ISSUE-1644-text-heading-commit-click.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1644_text_heading_commit_click.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1644-text-heading-commit-click.md
```
