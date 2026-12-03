# 結末に進めない経路の検査

## 1. まとめ

「作品の検査…」で、開始から入れる場面のうち、どの分岐をたどっても最終の結末に出られない経路を案内する。「問題の場所へ」で、その流れに入る場面を編集画面で開く。

![負けたときだけ結末へ進めない流れを検査する](images/story-route-inspector.png)

## 2. 決めたこと

- 所属勢力から指定した開始イベントを起点にする。指定が無い場合は編集画面で下見できる各イベントを起点とする。勝敗や選択肢、次章でつながる先まで調べ、選んだ結末で「次章なし」と明示した場合は章共通の次章より優先する。
- Luaを実行せず、両分岐を候補として扱う。文書だけで必ず行き止まる経路を案内する。壊れた参照は先に通常の検査で案内し、開始から届かない下書きや出口がある繰り返しは今回の対象外。
- 検査は編集内容とゲーム進行を変更しない。保存を妨げず、同じ画面でつなぎ直せる。既存の参照や保存時の検査も残した。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 負けた先・章循環・通常の分岐・1920×1080の画面から修正 | 10 | 0 |
| 既存の作品の検査 | 30 | 0 |
| 水路の街の勝敗から物語を進める | 24 | 0 |
| 戦略（`dcedb91280542acf`） | 合格 | 0 |

1. 勝利を結末へ、敗北を自分自身に戻る会話へつなぐ。
2. 「作品の検査…」を開き、警告の行から「問題の場所へ」を押す。
3. 開いた会話の「クリック後」を結末につなぎ、再検査する。

作業元 `80d985c`、作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-story-route-inspector-dec03`。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_story-route-inspector.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/story-route-inspector.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd）
OK  prototypes/09_strategy/tests/editor_story_route_inspector.gd（許可：prototypes/09_strategy/tests/editor_story_route_inspector.gd）
結果：OK 4 件、NG 0 件
```
