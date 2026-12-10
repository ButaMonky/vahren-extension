# 作者と受取側を別のWindows環境に分けて配布作品を再生

## 1. 確認の範囲

#676。Windowsのホスト型ランナーを2台使う。作者側は空の作品から画面操作の経路で地理・人材・イベントを作り、正式な書き出しを行う。作者側は配布フォルダと、試験が照合に使う生成IDの対応だけをZIPに入れる。受取側は別のクリーンなチェックアウトでZIPを展開する。作者側のGodotキャッシュ、作業ファイル、ユーザープロファイル、セーブは移さない。

受取側で、両勢力の野戦勝利、開通、城の浮上、攻城直前の保存・再開、同じ保存からの攻城の勝利・敗北・撤退・時間切れを通す。製品のゲームロジックは変更していない。

- 起点 `750acbe796c202444418ce575a5c897966deaff5`。
- ワークフローの実行は検証用の `verify/portable-campaign-*` 枝への対象ファイルのpushに限定した。
- [Godot 4.7.2の公式配布](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)を使い、ZIPのSHA-256を照合する。
- [実行ログ](https://github.com/ButaMonky/vahren-extension/actions/runs/47343319339)
- ローカルの送受信の予備試験は送信528成功、受信162成功、失敗0。

別ホストの検証はヘッドレス。実画面1920×1080は #799 と #802 のローカルで検証済み。別の物理PCでの手作業や、別OSでの検証はこの試験の範囲外。

## 2. 一回目の実測

| Windows Server 2022 のホスト | 成功 | 失敗 |
| --- | ---: | ---: |
| 作者側 `GitHub Actions 1000003567` | 528 | 0 |
| 受取側 `GitHub Actions 1000003568` | 162 | 0 |

転送前・転送後・検証用に取得したZIPのSHA-256は `4CD2B96193ACA28E20C22F855CB6673AF0C7966131ECE0CF540C837FFFFA8827`。ZIPに配布用シナリオ、背景PNG、ID対応が入っている。戦闘地図など同梱済みの共通素材は受取側でも同じリポジトリから入れているため、このZIPはゲーム本体の入っていないPCで単独起動する形式ではない。

野戦は西682／東625刻みで勝利、攻城勝利は西1274／東1691刻み。敗北・撤退・時間切れも #802 のローカル検証と同じ刻みと結果だった。野戦の敗北・撤退・時間切れは #799 でローカル確認した経路で、今回の別ホストの再生には含めていない。

## 3. 最終版の再試験

転送用ActionsをNode.js 24対応の版に固定し、[再実行](https://github.com/ButaMonky/vahren-extension/actions/runs/47343765795)した。作者側 `GitHub Actions 1000003569` は528成功・0失敗、受取側 `GitHub Actions 1000003570` は162成功・0失敗。両側のZIPのSHA-256は `8DFF932637AD69935694D7CC15FF4350DA237CE55B5B190B29B157FB97299B04` で一致した。

Windowsホストで `tools/check_portable_campaign_runner.ps1 -Mode Send` と `-Mode Receive` を使う。受取側は転送前に求めたSHA-256と比較してから展開し、試験の失敗・エラー・成功行が無い終了を検出する。転送アーティファクトは7日間保持する。

## 範囲検査

~~~text
OK  .github/workflows/portable-campaign-windows.yml（許可：.github/workflows/portable-campaign-windows.yml）
OK  docs/codex/reports/2026-12-04_issue-676-campaign-remote-transfer.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_cross_host.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_cross_host.gd）
OK  tools/check_portable_campaign_runner.ps1（許可：tools/check_portable_campaign_runner.ps1）
結果：OK 4 件、NG 0 件
~~~
