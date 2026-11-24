# TASK-011：高さの道具に「坂を引く」「段々を引く」を足す

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-02 の 3 番目**（`docs/codex/tasks/BATCH-02.md` の決まりに従う）
- 元のブランチ：**TASK-010 の作業ブランチ `codex/TASK-010-tile-make`**（010 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-011-height-tools`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-011.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_height_tools.gd`
- C++ は変えません。

---

## 0. 何のための作業か
高さの道具には「上げる・下げる・平らにする・なめらかにする」がすでにあり、登れない段差は「表示 → 崖」で赤い線になります。
足りないのは、**2 つの点の間に坂や段々を作る**道具です（今は Python の生成スクリプトで作っていた）。

- **坂を引く**：始めのマスから終わりのマスへドラッグすると、高さが始めの高さ（そのマスの今の高さ）から「終わりの高さ」へまっすぐ変わる。幅はブラシの大きさ。
- **段々を引く**：同じように引くが、決めた数の平らな段に分ける（段々畑・ひな壇）。
- ドラッグ中は左下に「中の段差 最大 N（登れる／登れない段差ができる）」を出す。右クリックで終わりの高さを採る。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/height_shapes.gd
allow: prototypes/09_strategy/scripts/editor/height_shapes.gd.uid
allow: prototypes/09_strategy/scripts/editor/tool_height.gd
deny: prototypes/09_strategy/tests/editor_height_tools.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-011.diff`** を `git apply docs/codex/tasks/TASK-011.diff` で当ててください（TASK-010 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/height_shapes.gd`（新規） | `t_of`（始めから終わりへの位置 0〜1）・`ramp`（坂）・`terraces`（段々。段の数 2〜64）・`max_step_within`（中の段差のいちばん大きい値） |
| `scripts/editor/tool_height.gd` | やり方に「坂を引く」（`MODE_RAMP` = 4）・「段々を引く」（`MODE_TERRACE` = 5）。`end_h`・`steps`・`planned()`・`plan()`。坂・段々のときはいつも直線の形で引く。右クリックで `end_h` を採る |

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_height_tools.gd` → `高さの道具の試験：成功 29、失敗 0`
2. `editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. エディターで坂を1本引いた画面写真を1枚（無理なら「撮れなかった」と書く）。

最後に：
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-011_height-tools.md --base origin/codex/TASK-010-tile-make` → NG 0 件（010 を取り込んだ後なら `--base origin/prototypes-02-09`）。
5. `git status` がきれい。

## 4. やってはいけないこと
- `editor_height_tools.gd` を変える。差分に入っていない変更をする。
