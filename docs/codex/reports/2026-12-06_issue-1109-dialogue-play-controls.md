# #1109 会話の再生操作

## まとめ

演出のメッセージ窓と簡易会話に、オート、既読送り、履歴、窓を隠す操作を追加した。演出で文字が出ている間に送ると、その台詞を全文表示する位置に移る。もう一度送るとクリック待ちを解除する。オートは本文を読める間と、残っている声の両方を待つ。選択肢や出撃確認は手動で決める。

| 操作 | 確認 |
| --- | --- |
| 既読送り | 同じ台詞を二回開くと、以前に送った行だけを通過した。別作品は同じ台詞IDでも未読。設定で未読も送れる。 |
| 履歴 | 話し手と本文を一覧し、声を聞き直せる。開いている間は時計と再生中の音声が止まる。 |
| 窓を隠す | 右クリック、Delete、ボタンで切り替える。会話の時刻と声を保ち、左クリックまたはボタンで戻す。 |
| 保存再開 | クリック待ちの時刻、台詞、保存時の文字速度から再開。既読と履歴の内容は戦略セーブと別。履歴は現在の場面だけに保持する。 |
| 設定 | 文字速度50〜200％、オートの待ち0〜5秒、未読も送る設定を追加。簡易会話は既存どおり一度に全文を出す。 |
| 作品ごとの既読 | 移設した作品は作品IDで照合する。IDのない旧作品は内容から区別するため、内容を編集すると新しい既読記録になる。作者の下見は設定ファイルに書き込まない。 |

![声を聞き直せる会話の履歴](images/issue-1109-dialogue-history.png)

## 手で確かめる

1. 「イベントを作る」でメッセージ窓のある演出を試遊する。本文の途中をクリックし、全文表示と次の台詞への送りを分けて試す。
2. 右下の「オート」「既読送り」を試す。Ctrlを押している間も既読送りになる。
3. 「履歴」またはホイールを上へ動かし、声付きの行を選んで「声を再生」を押す。「会話に戻る」で元の位置を確認する。
4. 「設定」でオートの待ちと文字速度を変え、途中保存から開き直す。選択肢と出撃は自分で決定する。

## 検証

| Windows、Godot 4.7.2、1920×1080 | 成功 | 失敗 |
| --- | ---: | ---: |
| 会話の操作・台詞と音声・既読の分離・保存再開 | 41 | 0 |
| 既存のクリック待ち | 17 | 0 |
| 既存の簡易会話の行編集と再開 | 27 | 0 |
| 既存の簡易会話の音声 | 33 | 0 |
| 既存のメッセージ窓の制作と移設 | 48 | 0 |

試験で、オートが再生済みの声の長さまで重ねて待つ問題を修正した。レビューで、窓を隠した間に音声だけ進む、速度50％で待ちなしの台詞が途中で切れる、オート設定の小数が表示されない問題も見つけて修正した。通常の戦闘計算と地図の読み書きは対象外。範囲検査 OK 11件、NG 0件。

共通の窓スタイルと簡易会話の文字送りの統一は #626 で扱う。同時刻に複数のメッセージ窓を重ねた時は、その時刻の送りを一つにまとめる。今回の受入作品は1つの窓を使った。20行の全行に表情と声を付け、通常タイトルから別環境で完走する確認は #1110。

起点 `74e41ec8`。枝 `codex/dialogue-play-controls`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-vt-author-audit-dec05`。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_clock.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_message.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_dialogue_read.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_main.gd
allow: prototypes/09_strategy/data/system/settings.json
allow: prototypes/09_strategy/tests/editor_story_dialogue_controls.gd
```
