# ISSUE-2302 原作移植の明示アイコン層だけを黒抜きにする

- 原作移植で黒キーを確認して明示した技能アイコン層だけ、画像中の完全な黒を透過にする。印は真偽値true、層の透明度値はゼロ（省略時の既定もゼロ）を条件とする。手作り・未指定・半透明・近黒・非黒を変えない。
- 同じ素材を自作・原作で共有しても元画像を変更せず、キャッシュを分離する。処理できない場合は元の画像を表示。既存の合成順・アイコン32px・表示選択を保持。
- 範囲は表示側と素材なし回帰のみ。現用データへの印や素材・既存保存形式は変更しない。

```scope
allow: prototypes/09_strategy/scripts/unit_profile_panel.gd
allow: prototypes/09_strategy/tests/check_issue_2302_black_key.gd
allow: prototypes/09_strategy/tests/check_issue_2302_black_key_click.gd
allow: prototypes/09_strategy/tests/fixture_2302_pixels.tres
allow: docs/codex/tasks/ISSUE-2302-layer-black-key.md
allow: docs/codex/reports/2026-12-20_ISSUE-2302-layer-black-key.md
```
