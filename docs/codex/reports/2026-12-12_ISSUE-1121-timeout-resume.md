# 作業報告　ISSUE-1121 東西の野戦時間切れ後の戦果と再開

- 作業者 Codex、2026-12-12。起点 `530d84d774bb9f88a7417197a2877db77c471717`。
- 枝 `codex/1121-timeout-resume-acceptance`、作業場所 `C:/Users/Saito/.codex/worktrees/event-editor-1137-audit/vahren-extension`。正式仕様 `docs/codex/tasks/ISSUE-1121-timeout-resume.md`（登録 `c2c93c1a`）。
- [#1121](https://github.com/ButaMonky/vahren-extension/issues/1121) · [先行経路表 #1151](https://github.com/ButaMonky/vahren-extension/pull/1151) · [西側の見本の先行試験](https://github.com/ButaMonky/vahren-extension/issues/1121#issuecomment-7636113996)

## 結果

「返し潮の灯台」の写しで両野戦の制限を180秒から2秒にして保存。通常プレイ用ゲームに書き出し、ゲームフォルダーを移し、作者側の試験用シナリオを外した。ゲーム選択から「登録」を押し、選択窓に移設先の `game.json` を渡した。通常タイトルで両方の勢力を選び、それぞれ保存なしの対照と戦果F5後の再開を比較した。

| 両野戦の確認 | 西側 | 東側 |
|---|---|---|
| 時間切れと領有 | 60刻み。番衆が領有を維持 | 60刻み。番衆が領有を維持 |
| 帰還 | サヤと西の隊が各7兵で西の桟橋へ | トウマと東の隊が各7兵で東の詰所へ |
| 戦果後の資金と経験値 | 勢力資金590、出撃側の経験値は増えない | 勢力資金480、出撃側の経験値は増えない |
| 専用の会話と結末 | `w_field_timeout` → `w_field_timeout_end` | `e_field_timeout` → `e_field_timeout_end` |

戦果画面で実F5を押し、空だった登録ゲーム専用枠に戦果が保存された。同じ枠をランチャーから通常タイトルに入り直して2回開いた。保存のバイト列は同一。帰還先、兵数、行動済み、経験値、両陣営の資金は対照と一致した。時間切れのフラグは保存に入り、会話分岐に使った後に消費された。結末まで戦果は重複しなかった。

## 試験ファイルと実行

- `prototypes/09_strategy/tests/check_issue_1121_timeout_resume.gd` に移設・登録・両勢力の受入を追加。製品ファイルと公開関数の変更はない。
- Godot 4.7.2 を `--headless --audio-driver Dummy --path prototypes/09_strategy --script res://tests/check_issue_1121_timeout_resume.gd` で起動。新規の隔離プロフィールを子プロセスで検査し、専用枠だけを使う。
- ゲーム選択画面から登録を開き、移設先の `game.json` を選択。通常タイトルでそれぞれの勢力を選び、章の指示から出撃して時間切れまで進める。戦果画面でF5、通常タイトルの「続きから」で再開する。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `check_issue_1121_timeout_resume` | 100 | 0 |
| `check_returning_tide_field_timeout` | 36 | 0 |
| `check_returning_tide_defeat_withdraw` | 52 | 0 |
| `check_campaign_result_resume` | 20 | 0 |
| `editor_issue_1132_defeat_resume` | 96 | 0 |

独立レビューで登録と試験枠の隔離、保存の同一性、戦場の生存兵からの独立した集計を照合した。名前付きボタンの有効・表示状態と、登録ファイル選択窓の表示も検査した。範囲検査NG 0。

## 残り

画面のボタンとファイル選択のシグナルを使い、通常の登録と戦闘確認の処理を通した。実マウス、音声の実聴、別PC、OSプロセスを完全終了してからの再開は未確認。攻城・手動撤退・選択分岐を含む #1121 全体の受入は継続する。

## コミット

- `c2c93c1a` 受入範囲を登録
- 東西の時間切れ受入試験と本報告を追加
