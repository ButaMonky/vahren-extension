# #1645 レイヤー名の入力と自動番号
#1563 第1段階。519e6874。AviUtl2 2.1.21a の空き段・使用段で実測。見出しに自動番号を出しても名前の入力は空。台詞と入力して再表示、空にして再表示を確認。窓358×45、入力欄(46,12)300×21を共用する。実測を根拠に既存試験のLayer2初期値を空欄＋見出しLayer2へ訂正し、対象段・履歴・取消を確認。
実機で3段目のLayer3は手入力なら保存されるため、名前を消す条件を空文字だけにする。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_caption.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_keys.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-caption.md
allow: docs/codex/reports/images/issue-1645-layer-caption.png
```
