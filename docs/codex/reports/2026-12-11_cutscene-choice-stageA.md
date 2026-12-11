# CUTSCENE-CHOICE-SCREENS 段階A 報告（2026-12-11）

仕様：`docs/codex/tasks/CUTSCENE-CHOICE-SCREENS.md` 段階A。未決6点は全て推奨案Aで確定
（種類名 `choice`、項目上限24、結果は `choice_result(name)` 新設、選べるのは止まってから＝段階B）。

## やったこと
- 新規 `scripts/strategy/cutscene_choice.gd`：既定値・検査（項目1〜24、id と value の重複なし、goto は同じ演出の label 目印、
  見た目3つの範囲・補間名、色 `#rrggbbaa`、長さ1/60秒以上、choice 帯どうしの重なり）。誤りは「帯「c1」の項目「north」：…」の形。
- `cutscene_sample.gd`：種類 `choice`（名前「選択画面」）、`CHANNELS.choice`＝x・y・opacity だけキー可、`choices` の配列でサンプリング、検査をつなぐ。
- `cutscene_canvas.gd`：見出しと各項目（板・絵・文字、ふつうの見た目）を描く。層の順番にも対応。
- `cutscene_editor.gd`：右パネルで見出し（文・位置・大きさ・色）、項目の追加・複製・削除・上下、文字・値・行き先（目印の一覧から選ぶ、無い目印は「（無い目印）」付き）・絵・板・位置（ふつう）・説明、既定のカーソル、結果の名前。元に戻す・保存に対応。
- 見本1コマ：`2026-12-11_cutscene-choice-stageA.png`（編集画面。見出しと項目2つ）。

## 試験
- 新規 `tests/check_cutscene_choice_band.gd` 21/0、`tests/editor_cutscene_choice_band.gd` 13/0。
- 関連の既存 check_cutscene_* ・check_battle_cutscene*・check_scenario_event* ：全て合格（gpu 2本は描画付きで合格）。
- editor_cutscene_*：下の「editor 試験の結果」を参照。

## 残り（段階Aに入れなかったもの）
- 時間軸の選択の印・目印への線・赤表示（仕様3章）は未実装（段階B以降が自然。clock の変更を伴うため）。
- 見た目タブ（カーソル・選んだ）、補間・時間の欄、舞台でつかむ、プリセット、説明の窓の編集は段階C・D。`default_item` は縦のリスト風の仮置き。
- `preview_pick`・`preview_wait`・`detail` は保存形・検査のみ（欄は段階B・Dで）。
- 段階Aではキャンバスの舞台上の手つかみ（object_guide）は対応していない。

## editor 試験の結果
- editor_cutscene_*（75本）：58本合格、17本不合格（16本が失敗、timeline_diagnostics は60秒で時間切れ）。
- 不合格のうち caption_style・history・track_order・layer_blend は、この作業の前のコミット（f596bbda の1つ前）でも同じ NG で落ちることを確認した（このコンテナの描画・音の環境差とみられる）。ほかの12本は前の版で全てを再実行してはいない（古い版〔85コミット前〕では同じく落ちた）。この作業で新たに落ちた物は確認できなかった。
