# 作業報告：#1137 戦場に同梱したコマ画像と配置物の絵を修復する

- 担当 Codex。起点 `50e3a608548bdd4a7d09d9012cce808d79ee145f`。枝 `codex/1137-bundled-map-sheet-repair`。
- 正式仕様 `docs/codex/tasks/ISSUE-1137-bundled-map-sheet-repair.md`。登録コミット `7b6a4717`。
- [#1137 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/1137#issuecomment-7633886895) · [#228 の担当記録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7633887582)
- 作業コピー `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。

## 1. 変更

「作品の検査」で、戦場の同梱コマ画像と配置物の画像が欠けた場所を案内する。同名ギミックは台本ID、同じ物の接続絵は向きで区別する。複数の物が使う同じコマ画像は保存上の一欄として扱う。

既存の「素材を選び直す…」で選んだ欄だけを戦場のコピーへ適用する。コマ数と横幅が合わない画像は拒否。別の欄が欠けていてもその欠落を残し、以前から正常な画像をコピーへ移す。足元・コマ数・速度・再生時間・区間は既存の設定を使う。

| ファイル | 変更 |
| --- | --- |
| `gimmick_sprite_assets.gd` | 安全な画像欠落に台本キーと保存欄を添える |
| `object_loop_assets.gd` | 共有コマ、静止画、接続方向ごとに正確な保存欄を添える |
| `scenario_assets.gd` | 前回の戦場コピーに同梱コマ等を追加。適用時の再検査と画像幅の確認を行う |
| `editor_issue_1137_bundled_sheet_repair.gd` と UID | 同名の複数欄、段階修復、別名保存、配布と移設の試験 |

## 2. 確認した操作

1. 同じ名前を持つ2つのギミック、静止画、向きの異なる2つの接続絵、2種類の物で共有するコマ画像を欠落させた戦場を使う。通常の「作品の検査」に該当する6欄がすべて出る。
2. 一行を修復し、残り5行を維持。検査済みの古い行とコマ数に合わないPNGは拒否。接続絵には向きごとに別の色を選び、1回に選んだ欄だけが検査から消えることを確認。
3. 別名保存し配布用に書き出す。選び直したPNGと以前から正常だったPNGを元の場所で読めなくして、移設先の厳格な読込と、向き別の画素・足元・時間・区間を照合。元の戦場JSONのSHAは維持した。

## 3. 試験

Windows Godot 4.7.2、専用プロフィール、ヘッドレス・音声 Dummy。下記は終了0・標準エラーなし。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `editor_issue_1137_bundled_sheet_repair` | 24 | 0 |
| `editor_issue_1137_map_asset_repair` | 19 | 0 |
| `check_scenario_asset_repair` | 84 | 0 |
| `check_portable_object_loops` | 29 | 0 |
| `editor_autosave_gimmick_sprites` | 14 | 0 |
| `editor_portable_object_loops` | 17 | 0 |
| `check_strategy_project_inspector` | 32 | 0 |
| `check_portable_scenario` | 27 | 0 |
| `check_battle_cutscene` | 24 | 0 |
| **計** | **270** | **0** |

製品の修正前は専用試験の6欄の案内で失敗。製品スクリプト3件の check-only 成功。独立レビューで製品のマージ阻害指摘なし。試験指摘に従い、接続方向ごとに色を分け、消えた欄を都度照合した。範囲検査 NG 0。承認済みの保護仕様書は別コミットに登録した。

## 4. 継続

専用試験は修復済み作品の移設、実行時と共通の画像読込とテクスチャ内容まで。修復後の戦闘に表示された画面の画素比較・音声の実聴・別PCは未実施。既存の `editor_portable_object_loops` は通常戦闘で地図と配置物のコマを読めることを確認した。地形・人材・技・骨を含む #1137 の包括受入を継続する。
