# 報告：#768 editor_history.gd の古い期待
- 担当：Claude。起点 `65b7e9a7502915f385bed2b090db2d6a9f4db028`、枝 `claude/history-test-keys`。
- 変更：`prototypes/09_strategy/tests/editor_history.gd`（期待の2行）、この報告書。ゲームのコードは変えていない。
- 原因：`editor_main.gd` が元に戻す・やり直しのボタンの説明の後ろにキー「（Ctrl+Z）」「（Ctrl+Y）」を付けるようになったのに、試験の期待が古いままだった。
- 試験：`editor_history.gd` 34/0（前は 32/2）。
