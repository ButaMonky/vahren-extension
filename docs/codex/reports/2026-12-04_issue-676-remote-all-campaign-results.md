# 同梱した戦場を別のWindowsホストで開き、全戦闘結果を確認

## 1. まとめ

#676 の追試。前回はゲーム本体に入っている戦場を受取側でも使った。今回は両勢力の野戦地図と灯台城の計3枚を外部素材として作者画面で選び、実際の地図JSONを配布ZIPに同梱した。別ランナーでそのZIPを受け取り、作者が作った参照からターン、会話、戦闘、帰還、結末まで通した。

受取側では以前の野戦勝利と攻城の4結果に加え、野戦の敗北・撤退・時間切れも、両勢力について全て確認する。野戦時間切れは作者画面で2秒に変更して別名保存した作品を使う。攻城時間切れは再開した試遊だけを2秒に変更し、元のセーブは保つ。

起点 `c881e1dd054a9e49ebd6b639e884d4cc64e2e07d`。コードの変更は試験・検証スクリプトのみで、製品、戦闘計算、地図読み書きは変更していない。

## 2. 成果物と制約

ZIPにシナリオ、背景PNG、戦場JSON3枚、試験用の生成ID表を収録した。戦場のJSONは配布先の `./assets/` 以下を参照し、作者側の元ファイルから読めない別ホストで再生した。ゲームの共通データ、ネイティブ拡張、Godot本体は受取側のクリーンな環境に準備している。

受取側の通常野戦・攻城はネイティブ戦闘。敗北・撤退・時間切れでは守備側の領有、戦場で数えた生存兵による帰還、作者が接続した会話と結末を検査した。Windowsホスト間の実行はヘッドレス。別OSと物理PCでの手操作は実施していない。

- [別Windowsホストでの実行](https://github.com/ButaMonky/vahren-extension/actions/runs/47344788131)
- 前回の比較 [別ホストでの配布作品再生](2026-12-04_issue-676-campaign-remote-transfer.md)

## 3. 実行結果

| 環境と経路 | 成功 | 失敗 |
| --- | ---: | ---: |
| Windowsの作者ホスト、作成と書き出し | 534 | 0 |
| 別Windowsの受取ホスト、野戦勝利から攻城の全結果 | 165 | 0 |
| 同じ受取ホスト、野戦の敗北・撤退・時間切れ | 125 | 0 |
| ローカルの1920×1080実画面、同梱地図で野戦の非勝利6経路 | 126 | 0 |

送信前と受信後のSHA-256は `A037BA1F46EF015FF73B5EEC6F368F9B2AE4D3AFCCAE60461CD6C476F338499F` で一致。ローカルでも書き出し534、再生165と125が通った。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-676-remote-all-campaign-results.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_author_events.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_author_events.gd）
OK  prototypes/09_strategy/tests/editor_returning_tide_authored_field_results.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_authored_field_results.gd）
OK  prototypes/09_strategy/tests/editor_returning_tide_cross_host.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_cross_host.gd）
OK  tools/check_portable_campaign_runner.ps1（許可：tools/check_portable_campaign_runner.ps1）
結果：OK 5 件、NG 0 件
~~~
