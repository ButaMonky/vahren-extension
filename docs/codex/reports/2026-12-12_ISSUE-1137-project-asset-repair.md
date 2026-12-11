# 作業報告：#1137 人材・兵種・勢力などの素材を通常の作品検査から修復する

- 担当 Codex。起点 `b2b37c21d9a72e9bec1ee0d10e8ab239f11172d7`、枝 `codex/1137-project-asset-navigation`。
- 正式仕様 `docs/codex/tasks/ISSUE-1137-project-asset-repair.md`（登録 `35defdd7`）。
- [#1137 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/1137#issuecomment-7634184991) · [#228 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7634185671)
- 作業場所 `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 1. 変更

「作品の検査」に戦略地図の背景、勢力の旗と紋章、人材の顔画像、人材と兵種の動き・部品を表示する。それぞれ地図・勢力・人材・兵種で絞り込める。「問題の場所へ」と既存の素材選択窓で該当する画像・動きを差し替える。

| ファイル | 内容 |
| --- | --- |
| `scenario_assets.gd` | `project_issues` で専用修復と同じ参照先を検査。使用欄と動きの文書を再照合。部品の番号と文書の照合値を同じ読込から作る。 |
| `scenario_project_inspector.gd` | 通常検査への追加とカテゴリ表示。 |
| `editor_issue_1137_project_asset_repair.gd` と UID | 同名人材、骨の部品、同名の表情・口の形、区切り文字を含む別の欄、古い行、別名保存と配布、IDが空の旧文書の同梱を確認。 |

## 2. 確認方法と結果

1. 同名の人材2人と、人材と兵種が共有する動きを使う作品で素材を退避し、通常の作品検査を開く。表示名が同じでも、人材IDや部品の識別情報で区別する。
2. 同名の人材の1人だけ顔を差し替え、共有している動きの部品の1枚を選び直す。元の動きJSONと、兵種に指定されている元の動きは保持する。
3. 表情や口の形の名前と部品IDが重なっても、別の欄へ書き込まない。検査後に部品の並びを変えた外部の動き文書や、作り直された顔画像欄には古い診断を適用しない。
4. 指摘をすべて直して別名保存・厳格再読込、配布版を移動。元画像と動きの文書を元の場所から退避し、顔・背景・旗・紋章と骨の部品の画像を移設先から読み出した。IDが空の旧来の人材・勢力の画像も同梱された。

Windows Godot 4.7.2、ヘッドレス、Dummy音声、隔離プロフィール。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `editor_issue_1137_project_asset_repair` | 35 | 0 |
| `editor_person_portrait_dialogue` | 26 | 0 |
| `editor_faction_identity` | 22 | 0 |
| `check_scenario_asset_repair` | 84 | 0 |
| `editor_scenario_asset_repair` | 44 | 0 |
| `editor_issue_1137_map_asset_repair` | 19 | 0 |
| `editor_issue_1137_bundled_sheet_repair` | 24 | 0 |
| `check_strategy_project_inspector` | 32 | 0 |
| `editor_issue_668_navigation` | 51 | 0 |
| `check_portable_scenario` | 27 | 0 |
| **計** | **364** | **0** |

修正前は通常検査に欠落画像が出ず、専用試験は失敗。表情名と部品IDを文字でつないで指定が重なるケースも再現し、該当欄を一件ずつ照合する修正後は合格した。独立レビューの指摘を反映。製品ファイル2件の構文確認、範囲検査 NG 0。承認済みの保護仕様書は別コミットで登録した。

## 3. 継続

専用試験は修復版の移設と素材の読込まで。専用の人材顔絵・会話の回帰と欠落戦場の通常戦闘の回帰は実行した。今回の素材を使う戦闘での全画素比較、音声の実聴、別PCは未実施。存在するが壊れた部品画像や動き文書の検出、地形ライブラリや技の外部素材の扱いは別に確認が必要。
