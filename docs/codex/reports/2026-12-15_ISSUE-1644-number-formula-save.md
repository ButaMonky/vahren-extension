# 作業報告：ISSUE-1644-number-formula-save 数式入力中の保存

- 担当：Dot、2026-12-15（日本時間）。独立 Windows クローン `formula-save-97b7a582-d27cb/repo`、実行は隣接する検証専用コピー。
- 枝 `dot/1644-number-formula-save`、元 `prototypes-02-09` の `97b7a582a3e5ece2f9fe86fe96d30502903b8ba2`。
- [対象と作者の個別承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7706688242) / [旧版の再現](https://github.com/ButaMonky/vahren-extension/issues/1644#issuecomment-7696842544)。提出先と最終コミットは #228 へ記録。

## 1. まとめ

拡大率欄で `5^3` を入力したまま保存すると、Enter なら125%なのに6%が記録されていた。
通常保存と別名保存の直前、カットシーン用数値欄だけ Enter と同じ式処理を先に呼ぶ。保存形式や共通の入力部品は変えていない。
元ファイルと新規ファイルの再読込、別名保存の取消と取り消し操作を、合成作品で確認した。

## 2. 仕様の項目ごとの結果

| 項目 | 結果 |
|---|---|
| Enter 前の Ctrl+S／Ctrl+Shift+S | 画面・保存先の厳格再読込とも125%。別帯75%を含む作品全体の一致、履歴・通知各1回を確認 |
| 別名保存の取消 | 原本の SHA-256 とフォルダー内のファイル一覧は不変。125%の編集と未保存印を保持し、Undo 1回で100%・未保存なし |
| 対照 | Enter と直接入力 `125` は125%、Esc と無効式 `5**3` は100%・履歴なし |

## 3. 変更ファイル

- `docs/codex/tasks/ISSUE-1644-number-formula-save.md`：個別承認による正式仕様1枚のみ新規。
- `prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd`：通常保存・別名保存の直前に限り、対象欄だけ式を確定。
- `prototypes/09_strategy/tests/editor_issue_1644_number_formula_save.gd`：2本のテキスト帯を持つ合成作品と7条件を新設。
- `docs/codex/reports/2026-12-15_ISSUE-1644-number-formula-save.md`：本報告。

## 4. 公開関数

追加なし。内部の `_commit_focused_number` に既定値 false の引数を追加。修復用下書きの `_request_repair_draft` は引数なしのまま。

## 5. 試験と検査

Windows Godot 4.7.2、無音・ヘッドレス。検証コピーで `--headless --audio-driver Dummy --path <試作09のコピー> --script res://tests/<試験>.gd`。専用試験は同じファイルを修正前後で実行。実マウスでなくウィンドウへの合成クリック・キー入力。別名保存窓の確定・取消は各ボタンの pressed シグナル。

| 試験 | 成功 | 不一致 |
|---|---:|---:|
| editor_issue_1644_number_formula_save（修正前） | 40 | 10 |
| editor_issue_1644_number_formula_save（修正後） | 50 | 0 |
| editor_cutscene_length_ctrl_save | 5 | 0 |
| editor_strategy_quick_save | 6 | 0 |
| editor_repair_draft_save | 39 | 0 |
| 別担当の独立5本（通常・別名・無効式・通常10%など、別集計） | 169 | 0 |
| 追加対照 editor_number_slider（起点／修正後の各回、本件の集計外） | 78 | 1 |

修正前の不一致は通常保存2、無効式3、別名取消2、別名確定3。試験準備時に直接フォーカスだけでは全選択にならなかったため、中央をクリックしてから入力する形に直し、改修前の再現からやり直した。初回の `--import` では LuaAPI の既定値の警告を PowerShell がエラー扱いしたため、その回の正常終了は未確認。地図を使う既存試験の初回は画像キャッシュ不足で除外し、独立した手元の検証用コピーと画像・取込設定を照合して描画素材のキャッシュを検証用に補った上で再実行した。製品と専用試験の `--check-only` は各終了0。専用修正後と直接対照3本は計100成功、終了0・標準エラーなし。独立5本も旧156成功・13不一致から全項目一致。

```
python -X utf8 tools/check_scope.py --spec docs/codex/tasks/ISSUE-1644-number-formula-save.md --base 97b7a582a3e5ece2f9fe86fe96d30502903b8ba2
OK  docs/codex/reports/2026-12-15_ISSUE-1644-number-formula-save.md（いつでも可：docs/codex/reports/**）
NG  docs/codex/tasks/ISSUE-1644-number-formula-save.md（全体で禁止：docs/codex/tasks/**）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/tests/editor_issue_1644_number_formula_save.gd（許可：prototypes/09_strategy/tests/editor_issue_1644_number_formula_save.gd）
結果：OK 3 件、NG 1 件
```

常時保護の全体禁止を改変しない。AGENTS.md §2・§3 の例外はこの仕様書1枚のみ。#228 登録済み4パスの完全一致を別検査。同じ判定器で仕様書以外の3件は NG 0、`git diff --check` も問題なし。独立静的レビューで製品・仕様・試験に必須修正なし。

## 6. 手で確かめる方法

1. 保存済み作品でテキスト帯を2本置き、拡大率を100%と75%にする。
2. 先頭の帯の拡大率をクリックし `5^3` と入力、Enter を押さず Ctrl+S。再度開いて125%と75%を確認する。
3. 同じ初期条件で Ctrl+Shift+S。別名で保存し、新しい作品だけ125%になることを確認する。
4. 今度は別名保存をキャンセルする。編集値125%を確認し、取り消し1回で100%へ戻す。

## 7. 未確認

AviUtl2 実機との同時比較、実マウス、実描画、別PRとの組み合わせは未確認。修復用下書きでの式入力自体は変更対象外。

## 8. 判断

式評価を複製せず、数値欄が既に使う `_apply_formula()` に型を確認して委譲した後、従来の `SpinBox.apply()` を1回呼ぶ。一般の数値欄はそのまま。

## 9. 対象外

`editor_number_slider` の「遅れて開く窓も含め旧部品の作成は0」は起点と修正後で同じ不一致（終了1）。既存の `scripts/editor/auto_objects_form.gd:45` などで `SpinBox.new()` を使用しているため。対象の `scripts/strategy/` はこの検査の検索先ではなく、既存試験の期待値は変更していない。

#2083 の相対ドラッグ処理・共通スライダー・既存試験・保存形式・他の保護文書には変更なし。

## 10. コミット

専用枝のコミットと提出先は独立確認後に #228 および PR のコミット欄へ記録する。
