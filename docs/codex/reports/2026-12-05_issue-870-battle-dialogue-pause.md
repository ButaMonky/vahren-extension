# 戦闘を止めてクリック送りの会話を再生する

Issue #870、起点 `d5ce7a099e3eaca65ca9f4b21fff7cf7622c95d6`、枝 `codex/battle-dialogue-pause`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

## まとめ

ギミックの「戦略演出」で「演出中は戦闘を止める」をオンにすると、開始刻みで戦闘・制限時間を止め、演出だけを進める。演出にクリック待ちを置けば、その時点で「次へ」、Enter、Space、または左クリックを待つ。最後まで再生すると、設定していた戦闘速度で元の刻みから続く。

発生条件には Issue #866 の人材判定を使用できる。タイムラインの下見では再生位置を移動できる。同じ刻みに複数ある停止演出は、台本順で1本ずつ再生する。クリック待ちの位置、経過時間、すでに再生した演出は戦闘セーブの表示情報に入れる。

![隊長の戦闘不能で止まった戦場の上に、台詞と「次へ」を表示](images/2026-12-05_issue-870-battle-dialogue-pause.png)

## 確認

作者画面で戦闘停止と重ね表示をオンにした地図を保存し、通常の戦闘シーンで使用。早送りで開始後に隊長が倒れると、制限時間20秒の戦闘を次の刻みで止めた。台詞を待つ間は戦闘の刻みと残り秒数が進まず、押下後に同刻みの二つ目の演出を再生して戦闘へ戻った。戦闘のチェックポイントと表示情報を別インスタンスに戻す試験で、会話中と会話を終えた後の両方を確認した。表示状態の確認には通常シーンの復元処理を呼び、タイトルを経由するF5手操作は今回行っていない。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 戦闘を止める演出・Windows 1920×1080・画像記録 | 13 | 0 |
| 戦闘を止める演出・ヘッドレス | 12 | 0 |
| 戦闘に戦略演出を取り込む | 24 | 0 |
| 戦闘演出の重ね順 | 16 | 0 |
| 戦略演出のクリック待ち | 17 | 0 |
| 戦闘途中の復元 | 26 | 0 |

戦略の照合値 `dcedb91280542acf` 一致。C++と地図の読み書きは変更していない。既存の試験の変更なし。全試験と照合値7本の一括実行は行っていない。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-05_issue-870-battle-dialogue-pause.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-05_issue-870-battle-dialogue-pause.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/tool_gimmick.gd（許可：prototypes/09_strategy/scripts/editor/tool_gimmick.gd）
OK  prototypes/09_strategy/scripts/gimmick_view.gd（許可：prototypes/09_strategy/scripts/gimmick_view.gd）
OK  prototypes/09_strategy/scripts/main.gd（許可：prototypes/09_strategy/scripts/main.gd）
OK  prototypes/09_strategy/tests/check_battle_dialogue_pause.gd（許可：prototypes/09_strategy/tests/check_battle_dialogue_pause.gd）
結果：OK 6 件、NG 0 件
```
