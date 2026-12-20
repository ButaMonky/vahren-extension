# #1645 効果帯と音声フィルタの見出し
同じ codex/1645-effect-bands の 11d54327 で、音声フィルタと効果帯のどちらでも見出しの消音が解除できない。実寸比較1642/フィルタ効果確認2278/audio_check.gd で4件失敗。ISSUE-1645-effect-bands.md に加え、見出しの _hidden の音声種別判定と再現試験だけを対象にする。Dot #2235 の section は変更しない。既存音声と映像の確認、独立レビューを行う。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_effect_heading.gd
```
