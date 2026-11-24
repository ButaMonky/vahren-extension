# TASK-034：高さの道具に「段差をなおす」と「高さの刻み」を足す

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-03 の 3 番目**（`docs/codex/tasks/BATCH-03.md` の決まりに従う）
- 元のブランチ：**TASK-033 の作業ブランチ `codex/TASK-033-mask`**（033 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-034-height-fix`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-034.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_height_fix.gd`
- C++ は変えません。

---

## 0. 何のための作業か
- **段差をなおす**（やり方の 6 番）：なぞった所の段差を、となりとの差が `max_step`（今は 6）以下＝登れる坂になるまでならす。なぞった所の外は動かさない。決まった順（上の行から、左から）に調べ、変わらなくなるまで最大 256 回くり返すので、毎回同じ結果になる。左下に「ブラシの中の登れない段差 N か所」を出す。
- **高さの刻み**：1（刻まない）〜32。「段差をなおす」以外のどのやり方でも、決めた高さをこの倍数にそろえる（「段差をなおす」は差を 6 以下にするのが目的なので刻まない。刻みの設定も出さない）（Blender のスナップと同じ考え）。1・2・3・6 のボタンも置く。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/height_shapes.gd
allow: prototypes/09_strategy/scripts/editor/tool_height.gd
deny: prototypes/09_strategy/tests/editor_height_fix.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-034.diff`** を `git apply docs/codex/tasks/TASK-034.diff` で当ててください（TASK-033 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/height_shapes.gd` | `snap(h, step)`・`relax(cells, limit, get_h, inside)`・`count_steep(cells, limit, get_h, inside)` |
| `scripts/editor/tool_height.gd` | `MODE_RELAX` = 6・`snap_step`。`_put` と坂・段々で刻みにそろえる。段差をなおすの計算・説明・状態の文字。坂・段々かどうかの判定を `mode >= MODE_RAMP` から「4 か 5」に直す |

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_height_fix.gd` → `段差と刻みの試験：成功 22、失敗 0`
2. `editor_height_brush.gd`（成功 29）・`editor_height_tools.gd`（成功 29）・`editor_mask.gd`（成功 24）・`editor_history.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. 崖を「段差をなおす」でならした前と後の画面写真（無理なら「撮れなかった」と書く）。

最後に：
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-034_height-fix.md --base origin/codex/TASK-033-mask` → NG 0 件（033 を取り込んだ後なら `--base origin/prototypes-02-09`）。
5. `git status` がきれい。

## 4. やってはいけないこと
- `editor_height_fix.gd` を変える。差分に入っていない変更をする。
