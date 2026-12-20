# ISSUE-2229 技の下見は実際に当たったときだけ光らせる

既存の戦闘エンジンからの発光通知を技の下見に使う。消えた弾を命中とみなさない。通知された相手の位置・部品・時刻にだけ記録する。下見の発光時間、揺れ、弾道、当たり・HP、実戦描画、他のDevour実戦候補、既存配備は変えない。

```scope
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback.gd
allow: prototypes/09_strategy/tests/check_issue_2229_preview_contact.gd
allow: docs/codex/tasks/ISSUE-2229-preview-hit-flash.md
allow: docs/codex/reports/2026-12-20_ISSUE-2229-preview-hit-flash.md
```
