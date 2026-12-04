# 報告：#736 editor_portable_object_loops.gd が2回に1回失敗する
- 担当：Claude。起点 `1905dbc45571da3e4f81907f0e2ac7dec0ab8936`、枝 `claude/portable-loops-flaky`。
- 変更：`prototypes/09_strategy/tests/editor_portable_object_loops.gd`（`_recover_backup` だけ）、この報告書。ゲームのコードは変えていない。

## 原因
- `_recover_backup` で `capture()` すると、開いている2つのタブの両方の自動保存ができる。試験は見つけた `.work.json` の先頭（名前の順）を開いていたが、名前はタブごとのランダムな番号で始まるので、どちらのタブの物を開くかが毎回変わっていた。

## したこと
- 今のタブ（`ed.docs[ed.doc_i].autosave_id` で始まる名前）の自動保存だけを選んで開く。確かめる中身（物が2つ・コマ素材の問題が無い・区間が残る）は変えていない。

## 試験
- `editor_portable_object_loops.gd`：3回続けて 16/0（前は起点で2回に1回 15/1）。

## 確認できないこと
- Windows の PC での実行（直したのは試験の選び方だけなので、同じに通る見込み）。
