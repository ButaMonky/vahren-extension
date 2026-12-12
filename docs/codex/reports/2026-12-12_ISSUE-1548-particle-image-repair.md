# 作業報告　#1548 作品検査から粒子帯に埋め込んだPNGを直す

- Codex、2026-12-12。本線 `prototypes-02-09`、起点 `f84f14ac`、枝 `codex/1548-embedded-particle-repair`、仕様登録 `4e2a04ee`。
- 仕様 `docs/codex/tasks/ISSUE-1548-particle-image-repair.md`。関連 #1160・#1137・#668。
- 作業場所 `C:/Users/Saito/.codex/worktrees/audio-fx-package/vahren-extension`。

通常演出の粒子帯のPNGデータだけが欠けたとき、作者用の「開く…」で作品を開き、検査一覧で該当の帯まで戻る。同名の帯は章・場面・親子の帯IDを加えた表示で区別する。直下と入れ子で既存のPNG・連番・格子シートの選択操作を使う。ファイル選択の確定時にも対象と鍵を確かめる。

## 実装と試験

- `cutscene_sample.gd`、`scenario_event.gd`、`scenario_authoring.gd` は作者用の読み込みで画像の交換だけで修復できるものを受け入れる。欠落の一覧を通常検査と修復専用一覧で共有し、修復前の保存・書き出し・試遊を拒む。修復元は別名保存。
- `scenario_project_inspector.gd`、`strategy_map_editor.gd`、`cutscene_editor.gd` は検査から実際の帯へ移動し、既存の画像選択欄に結び付ける。ファイルを選んでいる間に保護が変わった場合は書き込まない。
- `editor_issue_1548_particle_image_repair.gd` はディスクからの作者用読込、正常な同名帯を維持した部分修復、入れ子の修復、鍵の再確認、別名保存、配布物の移設と交換元PNGを外した状態の粒子描画を確認する。
- 修正前は正常版の保存・作者用読込に成功し、PNG本体だけ欠けた版は作者読込で不合格。修正後は専用ヘッドレス33件、隔離デスクトップのVulkan34件合格。OpenGLでも命名確認を追加する前の描画を含む32件合格。Windows Godot 4.7.2、Dummy音声。
- 既存の関連試験6本で177件、変更した製品GDScript6本の構文検査に合格。範囲NG 0。独立レビューからの帯の表示名の指摘を反映した。
- 入れ子のPNGが欠けたままの場合は、帯を指す行と従来の場面全体のエラーが併記されることがある。物理操作と別PC、GPU粒子・戦場地図の粒子のこの経路は今回未確認。
