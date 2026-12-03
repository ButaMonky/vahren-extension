# 結末ごとに次の章を指定する

## 1. まとめ

戦略イベントの「結末」に「この結末の次章」を追加した。勝利と敗北から別々の章へ進み、そこで直前の戦闘結果や選択肢をLuaで使える。下見と通常プレイで同じ行き先を使う。

| 設定 | 動き |
| --- | --- |
| イベント共通の設定を使う | 既存のイベントと同じ。結末ごとの設定を消して、共通の次章を使う |
| この結末で終える | 共通の次章があっても、ここで戦略地図へ戻る |
| 別の章を選ぶ | その章を開き、直前の選択肢と勝敗を渡す |

![敗北の結末から撤退の章を指定する画面](images/chapter-end-links.png)

## 2. 変更したファイル

- `scenario_event.gd` の `chapter_exit(document)` で結末の接続と引き継ぐ情報を決める。型が合わない設定を検査する。
- `scenario_authoring.gd` で接続先の存在を確かめ、見つからない場合はイベントと結末を示す。
- `scenario_event_editor.gd` に結末の選択欄と、次章まで続く下見を足す。
- `strategy_main.gd` は同じ接続を通常プレイで使う。
- `check_chapter_end_links.gd` に作者の操作、開き直し、両方の章、共通の次章、終了の試験を追加する。

## 3. 確認

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 結末ごとの次章（1920×1080で起動） | 14 | 0 | |
| 戦闘結果の保存と再開 | 20 | 0 | |
| 制作から戦闘への通し試験 | 19 | 0 | |
| 水路の街の通し試験 | 24 | 0 | |
| 移動した作品の両勢力・全勝敗 | 69 | 0 | |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |

修正前には試験が「勝利の結末から次章を指定できる」で失敗した。新しい試験は戦略の物語画面に勝敗を渡し、接続先を確かめた。実際の戦闘とセーブ再開は別の既存試験で確認した。

## 4. 画面で確かめる

1. 戦略地図からイベントを開き、戦闘の「勝った後」「負けた後」に別々の結末を指定する。
2. それぞれの結末で「この結末の次章」を選ぶ。
3. 「下見」で勝利と敗北をそれぞれ選び、結末を閉じて次の章を確かめる。

## 5. 決めたこと

- 結末で明示した次章だけが、選択肢と勝敗を引き継ぐ。従来の共通の次章は既存データと同じ扱い。
- 作業元は `7213558`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-authoring-roundtrip-dec03`。

## 6. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_chapter-end-links.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/chapter-end-links.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_main.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_main.gd）
OK  prototypes/09_strategy/tests/check_chapter_end_links.gd（許可：prototypes/09_strategy/tests/check_chapter_end_links.gd）
結果：OK 7 件、NG 0 件
```
