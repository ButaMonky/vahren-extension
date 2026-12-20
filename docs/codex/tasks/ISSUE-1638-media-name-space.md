# #1638/#2506: 素材一覧で半角空白入りの名前を選ぶ

[#1638の事前登録](https://github.com/ButaMonky/vahren-extension/issues/1638#issuecomment-7883774623)と[#228の担当範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7883774994)。起点 `4a7153a50ffbc82dd3e64a96a1659f0f21d9c52b`、既存Draft #2506による `FileRows._gui_input` の限定変更。#2504と#2505は既に取り込み済み。

現行作者の素材一覧で、名前の続け入力中、1秒以内に半角Spaceを足した名前が実在するときだけ通常の文字入力にする。選択中の既存行および既存の接頭条件を公開ItemList APIで照合する。単独・時間切れ・該当なし・直接行を選び直した後のSpace、通常Enter、修飾キー、全角U+3000、他行・他枠・アドレス・ブックマークは既存経路。IME変換、作品保存、ゲーム、現用、AviUtl2比較は対象外。

既存の専用試験で、Windows合成入力の通常作者画面と実PNGの赤緑を測る。半角入りと空白なしの似た名前を区別し、正しいPNGを通常Enterで1回だけ配置し、Undo、時刻、別素材枠を不変にする。候補側ではGDScript初期化と実行終端を確認する。全角は意図の変更なしを別対照で保全。物理キーは未検証の扱い。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_explorer_panel.gd
allow: prototypes/09_strategy/tests/acceptance/author_media_name_with_space.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1638-media-name-space.md
```
