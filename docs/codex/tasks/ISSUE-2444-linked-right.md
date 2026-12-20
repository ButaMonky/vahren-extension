# ISSUE-2444 同段で隣り合う普通文字の右端伸長

同じ段で隣り合う選択済み・無キーの普通文字帯2本で、選択中の帯Aの右端を伸ばす操作に限定する。従来どおり全体を検証し、Aの終了と隣Bの開始以外に差がない場合だけ、Aの元の辞書を使って時間欄を更新する。Bの確定、選択、下見、編集内容とUndo/Redoは従来どおり。3本以上、混種、キー付き、効果・クリップ、同段内の重畳、左端、短縮と旧保存は範囲外。

管理記録: #2444 comment-7881230251 / #228 comment-7881230408。起点 0c84b76ff0443a4f513978321c902e112f2cc6cb。

```scope
allow: docs/codex/tasks/ISSUE-2444-linked-right.md
allow: docs/codex/reports/2026-12-20_ISSUE-2444-linked-right.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_2444_linked_right.gd
```
