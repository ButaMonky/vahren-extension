# 作業報告：#1137 戦場に埋めた演出の素材を修復する

- 担当 Codex。起点 `4a70a73fa0b9e543f86359d9465b79b16ac30baa`。枝 `codex/1137-embedded-map-assets`。
- 仕様 `docs/codex/tasks/ISSUE-1137-embedded-map-assets.md`。登録 `dd82cfe4` と `16a117bc`。
- [#1137 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/1137#issuecomment-7633410751) · [#228 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7633411478)
- 作業コピー `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 結果と再現手順

1. 通常の「作品の検査」で同名の2拠点を拠点IDで見分け、戦場に埋めた演出の素材切れをそれぞれ選ぶ。
2. 「問題の場所へ」から「素材を選び直す…」を開き、別のPNGを選ぶ。選択した拠点の戦場だけを修復コピーに変える。拠点全体で同じ戦場を使う場合は、窓の「同じ戦場への指定をまとめて修復版へ切り替える」を選べる。
3. 検査後に別の戦場指定欄へ取り替えた場合や、元の地図を他の編集で変えた場合は再検査を求める。元の戦場JSONは上書きしない。
4. 再検査から欠落行が消える。作品を保存し、配布版を別フォルダーへ移した。元の画像と音声を読めなくしても、変更した背景、元からある背景、メッセージ窓の画像、台詞音声を配布版から読み出せる。

| ファイル | 内容 |
| --- | --- |
| `scenario_project_inspector.gd`、`scenario_assets.gd` | 通常の作品検査から戦場内の素材の診断を再利用する。地図の内容と拠点の戦場指定欄を照合し、素材を修復した地図のコピーを作る |
| `scenario_authoring.gd`、`strategy_map_editor.gd`、`scenario_asset_repair_editor.gd` | 既存の検査と素材選択からコピーを作る `repair_embedded_map_asset` に渡し、選んだ拠点の指定を修復版に切り替える |
| `battle_cutscene.gd` | 戦場の素材の共通走査にメッセージ窓画像と台詞音声を追加 |
| `editor_issue_1137_map_asset_repair.gd` と UID | 同名拠点、個別・一括修復、古い指摘の拒否、再検査、保存・再読込・配布と移設での同梱素材を確認 |

## 試験

Windows Godot 4.7.2。隔離したプロフィール、ヘッドレス・音声 Dummy。以下は全て終了0・標準エラーなし。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `editor_issue_1137_map_asset_repair` | 19 | 0 |
| `check_scenario_asset_repair` | 84 | 0 |
| `check_portable_scenario` | 27 | 0 |
| `check_battle_cutscene` | 24 | 0 |
| `check_strategy_project_inspector` | 32 | 0 |
| `check_issue_668_paths` | 23 | 0 |
| `editor_issue_668_navigation` | 51 | 0 |
| `editor_issue_668_open_choice_repair` | 21 | 0 |
| `editor_battle_signal_return` | 15 | 0 |
| **計** | **296** | **0** |

専用試験は製品変更前に「同じ戦場の欠落が両方の同名拠点に出る」で失敗。メッセージ窓画像と台詞を含む配布試験を追加した時点で、この2種類を移設先から読めず失敗した。再レビューの指摘を反映して両方とも合格した。変更スクリプト6件の構文確認も終了0・標準エラーなし。製品・試験・報告の範囲検査は NG 0。正式仕様書の登録は事前承認に基づく別コミット。

## 残り

この専用試験は修復した地図の厳格な再読込と、移設先の素材の実バイト照合まで。該当ギミックを通常戦闘で実際に発火させたときの画素と音声の実聴、別PCは未確認。専用のコマ素材や配置物の参照には検査で使用箇所を表示する経路があり、差し替えは現行の案内に従う。地形・組み物・人材・技・骨等を含む #1137 の全ケース受入は継続する。
