# #2251 続き：bright を変換ツールの印（vt_draw）なしでも原作の描き方にする

- ブランチ：claude/project-thread-ms3ksx（origin/prototypes-02-09 から）
- 方針（作者 2026-12-18）：原作の dat の値をそのまま書けば Ex 本体が同じ意味で動くよう Ex を直し、変換ツールの印は順に外す。

## 変えたこと
- `scripts/classic_shot_blend.gd`：`apply()` は vt_draw が無くても bright（true / "on"）を判定する。画像があれば原作 0x4C4295 の描き方（画像の RGB に頂点色を足して通常の α 合成、texture_add）、画像が無ければ従来の bright。ground の描画分類と caster_image の扱いは今までどおり vt_draw があるときだけ。
- 試験：`check_issue_2251_blend.gd`（印なしの bright の期待を新しくし、true/"on"・画像あり/なしを追加）、`check_classic_shot_looks.gd`（印なしで bright と画像がある部品の期待を2か所直した）。
- `docs/classic-adjustable-rules.md` に1行。

## なぜ
賢者の石(光) の雲（m_cloud、白、a=150、bright=on）は変換ツールが vt_draw を付けない（skill_compat.py は bright を `is True` で見ており、dat の文字列 "on" では付かない）。そのため Ex の加算描画になり、重なって白いもやになっていた。

## 確かめたこと
- check_issue_2251_blend 15/0、check_classic_shot_looks 71/0、check_classic_numeric_units 23/0、check_issue_1883_classic_shot_ids 10/0。
- 照合値は不変：check_determinism cb28a9fe94cc8b20、check_switch cff916ab0a8e1e91（描画だけの変更）。

## 残り
- 作者 PC の変換ツール skill_compat.py の bright 由来の vt_draw は不要になった（ground 用は残す）。
- 原作との見た目の比較は作者の実機で。
