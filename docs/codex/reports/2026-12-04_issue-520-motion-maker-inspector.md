# 作業報告 #520 ボーン・動きの制作画面を整理する

- 担当 Codex、2026-12-04
- 開始 `cf06a1e710dfa8dfe83fe67ee0ab4b6399284865`（`origin/prototypes-02-09`）
- 作業枝 `codex/motion-maker-inspector`
- 作業場所 `C:/Users/Saito/.codex/worktrees/motion-maker-inspector/vahren-harbor-field-and-siege-dec04`
- [Issue #520 の仕様と作業範囲](https://github.com/ButaMonky/vahren-extension/issues/520#issuecomment-7395671503)

## 1. まとめ

右欄では、画像パーツを選ぶと作品・選んだパーツ・変形・絵・描く順・角度補正がそれぞれ開閉できます。作品名は先頭の「作品」に置きました。上段はファイル操作・編集と下見の切り替え・道具を縦線で区切り、選択欄に「編集」「向き」「表情」「口の形」を添えています。

## 2. 仕様の項目ごとの結果

| 項目 | 結果 | 確認 |
| --- | --- | --- |
| 右欄のまとまりと作品名 | 完了 | パーツ選択で6見出し。骨の選択では骨の設定を表示し、選択と作業モードに応じた項目だけを出す |
| 上段で切り替えを見つける | 完了 | 1920×1080で二つの区切りと四つの選択欄が見える。手前・奥の切り替えとタイムラインを操作 |
| 開閉の記憶 | 完了 | パーツと骨、組み立てと動き、取り消し・やり直し、作品再読込、新しい画面で復元。作品データと履歴は開閉で変わらない |

## 3. 変更ファイル

| ファイル | 内容 |
| --- | --- |
| `prototypes/09_strategy/scripts/editor/motion_maker.gd` | 上段の区分、右の折り畳み、開閉の保存と復元 |
| `prototypes/09_strategy/tests/editor_motion_inspector.gd` | 制作画面の入力、開閉、向き、再読込、保存・履歴、作り直した画面での復元 |
| この報告書 | 操作手順と結果 |

外部向けの新しい関数はありません。

## 4. 試験

Godot 4.7.2。新旧の専用試験は別々の一時プロファイルで実行。画面ありの場合は `--resolution 1920x1080`、`--path prototypes/09_strategy --script res://tests/<下表の名前>.gd` を指定しました。専用試験ではマウス入力をビューポートに渡し、折り畳み見出しをクリックしています。

| 試験 | 条件 | 成功 | 失敗 |
| --- | --- | ---: | ---: |
| `editor_motion_inspector` | 旧版・画面なし | 0 | 1 |
| `editor_motion_inspector` | 新版・画面なし | 17 | 0 |
| `editor_motion_inspector` | 新版・画面あり、撮影を含む | 18 | 0 |
| `check_motion_maker` | 画面あり | 18 | 0 |
| `editor_motion_angle_corrections` | 画面あり | 25 | 0 |
| `editor_motion_bone_reparent` | 画面あり | 14 | 0 |
| `editor_motion_mesh_pins` | 画面あり | 13 | 0 |
| `editor_motion_part_layers` | 画面あり | 28 | 0 |
| `editor_motion_pose_mirror` | 画面あり | 25 | 0 |
| `motion_joint_limits_editor` | 画面あり | 19 | 0 |

旧版の失敗は画像パーツを選んでも右の6見出しが揃わない項目。新版の画面は `%TEMP%/vahren-520-window/motion-inspector.png`（1920×1080）。個別の構文検査と差分検査も合格。

```text
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd
OK  prototypes/09_strategy/tests/editor_motion_inspector.gd
OK  docs/codex/reports/2026-12-04_issue-520-motion-maker-inspector.md
結果：OK 3 件、NG 0 件
```

## 5. 手で確かめる

1. マップエディターで「ボーン・動き」を開き、左の「骨と絵」から画像パーツを選ぶ。
2. 右の「絵」と「変形」をクリック。上段の「向き」で手前と奥、「編集」で組み立てと動きを切り替え、組み立てに戻る。
3. 骨から画像パーツへ選び直し、開閉が戻ることを確認。「作品名」の編集を取り消し、開閉が保たれることを確認する。
4. 作品を別名保存して開き直し、同じまとまりが開いていることを確かめる。

## 6. 判断したこと・確認範囲

- 初回は「作品」「選んだパーツ」「選んだ骨」を開き、細かい項目は折り畳みます。開閉は作品ごとでなく PC 上の編集用設定に保存します。
- 画面検証は Windows の 1920×1080。複数の画面倍率は未確認です。
- 既存の制作試験で見本 PNG を直接読む際に Godot の書き出し向け警告が1件ありました。編集・保存の試験は通過しました。

## 7. コミット

- `e5ea059` ボーンと動きの制作欄を用途ごとに整理する
