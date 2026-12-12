# 作業報告　#1472 戦略地図背景・勢力旗・紋章の破損を修復する

- 担当 Codex。2026-12-12。
- 起点 `c029156bfc8de51aac82a62a8e993c86b2eb2428`。枝 `codex/1472-corrupt-project-images`。仕様 `docs/codex/tasks/ISSUE-1472-corrupt-project-images.md`。
- 作業場所 `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。[担当記録 #1472](https://github.com/ButaMonky/vahren-extension/issues/1472#issuecomment-7644633697)・[#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7644633353)。

## 結果

既存試験で同一パスの欠落と破損を照合した。修正前は通常検査が18件から15件になり、背景・旗・紋章の3欄が抜けた。破損時には配布前にも使用箇所を特定できず、追加した専用試験は2項目失敗した。

`scenario_assets.gd` で画像の内容を確認する既存判定に3欄を追加した。通常の作品検査・配布・同梱済み作品の読込で共通の判定を使い、同じ画像は検査の一巡につき一度だけ読む。公開関数、ファイル形式、画面配置は同じ。

- 通常の「作品の検査」から各指摘で「問題の場所へ」を押し、既存の素材選択で画像を一枚ずつ置き換えた。共有していた破損PNGを上書きせず、再検査で指摘が消えた。
- 別名保存して配布し、元画像を外して別フォルダーから読み込み、シアンの背景と青の旗・紋章を画素で照合した。
- 配布先の背景を改めて破損させると厳格読込が背景を示して止まり、作者用の読込では同じ背景を修復対象として表示した。

## 試験

Windows Godot 4.7.2、隔離プロフィールで `--headless --audio-driver Dummy --script res://tests/<試験名>.gd` を使用した。全試験で失敗0、標準エラーなし。

| 試験 | 合格 |
| --- | ---: |
| editor_issue_1137_project_asset_repair | 45 |
| check_strategy_project_inspector | 32 |
| check_scenario_asset_repair | 84 |
| check_portable_scenario | 27 |
| editor_faction_identity | 22 |
| 合計 | 210 |

作業範囲検査は仕様登録コミット `e7d680c0` 以降で実施。起点からの確認では仕様書1件に全体保護が適用される。起点との差分で、この仕様のほかに保護対象を変更していないことを確認した。独立レビューで取り込み阻害なし。配布先の旗と紋章の再破損は背景との共通処理を確認し、個別の再破損試験は背景で実施。物理マウスと実機描画は未確認。

## 確認手順

テスト用の作品で背景・旗・紋章にPNGを設定する。バックアップを取り、元の参照パスにPNGとして開けないファイルを置く。「作品の検査」で該当欄を選び、「問題の場所へ」から読める画像に変更する。再検査して別名保存し、作品を別の場所に書き出す。
