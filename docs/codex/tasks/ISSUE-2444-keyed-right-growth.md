# ISSUE-2444 普通文字のキーが増減しない右端伸長を軽くする

選択済みの単独の通常文字で、項目Xだけに作成済みキーがあり、全キーが変更前の帯内で、キー未選択・曲線窓未接続の場合の右端伸長だけを対象にする。キーの時刻・値と帯の辞書同一性を保ち、既存の時間欄更新・選択と再生位置同期・描画・履歴を使う。帯外キーの表示対象化、曲線窓を開いた場合、別のキー項目、グループ、連結、左端・短縮、別の素材、保存は変更しない。

管理記録: #2444 comment-7880992317 / #228 comment-7880992465。開始 ac051a918c52e177c00cf8279e7839aa9d661a30。

```scope
allow: docs/codex/tasks/ISSUE-2444-keyed-right-growth.md
allow: docs/codex/reports/2026-12-20_ISSUE-2444-keyed-right-growth.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_2444_keyed_right_growth.gd
```
