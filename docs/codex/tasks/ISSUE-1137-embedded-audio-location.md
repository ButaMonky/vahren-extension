# ISSUE-1137 埋め込み音源の重複行を見分ける

対象 #1137 の『作品の検査』で、埋込子シーンの欠落音源が同名・同時刻などで同一行表示になる場合のみ。表示に、編集画面で識別できる親の帯の順番を添える。同順でも区別が必要な場合だけ既存経路ID。1件の表示・ツールチップ・修復時の選択対象・他方の参照・プレビュー再生・作品データ・保存は変更しない。許可2パス `prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd` と `prototypes/09_strategy/tests/editor_issue_1137_embedded_audio_location.gd`。別管理仕様 `docs/codex/tasks/ISSUE-1137-embedded-audio-location.md` と必須同番号報告（資材なし）。Windows通常UI/16項目、赤は旧の同名同時刻行を区別できず、緑は親番号と修復対象のみ変更・残り1表示の復帰・子のPCM有音まで。

管理記録: #1137 comment-7880593583 / #228 comment-7880593729。開始 c2d4e61c12f61894f4525019474aad456213dc81。

```scope
allow: docs/codex/tasks/ISSUE-1137-embedded-audio-location.md
allow: docs/codex/reports/2026-12-20_ISSUE-1137-embedded-audio-location.md
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_embedded_audio_location.gd
```
