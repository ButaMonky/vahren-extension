# ISSUE-1543 通常の演出テキストに書体の素材指定を追加する

- Codex担当。起点 `ca851e58`、枝 `codex/1543-cutscene-text-font`。関連 #47・#1160。
- 演出の字幕・台詞の帯の任意のルート項目 `font` に、既存読込が扱うTTF・OTF・TTCの素材参照を保持する。従来の未指定の場合は今の書体を使用する。
- 下見・通常戦略・戦場が同じ帯の文字を描画し、本文・話者名の折り返しと操作枠の計測も同じ書体を用いる。書体を変えたときに古い文字幅を使わない。
- 作品と地図への同梱、移設後の参照、検査と既存修復の経路に追加する。作者が決める書体の選択画面・操作は別工程。既存の合格試験は変更しない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/battle_cutscene.gd
allow: prototypes/09_strategy/tests/editor_issue_1543_text_font.gd
allow: prototypes/09_strategy/tests/editor_issue_1543_text_font.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1543-cutscene-text-font.md
```
