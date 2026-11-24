# TASK-032：高さのブラシに「効き方の曲線」と「強さ」を足す

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-03 の 1 番目**（`docs/codex/tasks/BATCH-03.md` の決まりに従う）
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` に BATCH-03 を入れたコミットがあること）
- 作業ブランチ：`codex/TASK-032-brush-falloff`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-032.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_height_brush.gd`
- C++ は変えません。

---

## 0. 何のための作業か
今の高さのブラシは、範囲の中が全部同じだけ上がります（四角い台地のようになる）。Blender のスカルプトのように、
- **効き方の曲線**：平ら（どこも同じ。今まで通り）・なめらか・丸・とがり。真ん中ほど強く、端ほど弱く効く。
- **強さ**：0.05〜1.0。何度もなぞって少しずつ変えられる。なぞっている間は高さを小数でためるので、小さな変化が丸めで消えない。
を、「上げる・下げる・平らにする・なめらかにする」で使えるようにします。初期値（平ら・強さ 1）では今までと全く同じ動きです。四角・直線・塗りつぶしの形では効き方を使いません。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/height_shapes.gd
allow: prototypes/09_strategy/scripts/editor/tool_height.gd
deny: prototypes/09_strategy/tests/editor_height_brush.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-032.diff`** を `git apply docs/codex/tasks/TASK-032.diff` で当ててください。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/height_shapes.gd` | `FALLOFFS`・`FALLOFF_NAMES`・`falloff_weight(kind, d)`・`brush_weight(kind, c, center, radius)` |
| `scripts/editor/tool_height.gd` | `falloff`・`strength`・`_float`（なぞっている間の小数の高さ）。`begin_stroke`・`weight_at`・`_current`・`_put`・`_smoothed_f`。上げる・下げる・平らにする・なめらかにするを、効き目と強さで計算する。設定の画面（効き方の選択・強さの横棒） |

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり（`--rendering-driver opengl3` を付けた console.exe）：
1. `res://tests/editor_height_brush.gd` → `ブラシの効き方の試験：成功 29、失敗 0`
2. `editor_height_tools.gd`（成功 29）・`editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. 「なめらか」で丘を1つ盛った画面写真を1枚（無理なら「撮れなかった」と書く）。

最後に：
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-032_brush-falloff.md --base origin/prototypes-02-09` → NG 0 件。
5. `git status` がきれい。

## 4. やってはいけないこと
- `editor_height_brush.gd` を変える。差分に入っていない変更をする。
