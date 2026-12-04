# #643 「返し潮の灯台城」両勢力の野戦時間切れ

- 作業者はCodex。作業枝は `codex/returning-tide-native-timeout`。
- 起点は `prototypes-02-09` の `43b5fb8252f893e208b2fc2ba686aa5ad777888c`。
- 作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-dec04-returning-tide-native`。
- 対象は[独自キャンペーンの点検 #643](https://github.com/ButaMonky/vahren-extension/issues/643)。専用試験 `prototypes/09_strategy/tests/check_returning_tide_field_timeout.gd` と本報告を追加した。

## 確認した経路

作者画面で作品を開き、試遊タイトルで選んだ勢力の野戦章から戦略地図へ戻った。台本の出撃先に対する主力2隊の出撃要求を組み、通常の「戦う（戦闘画面へ）」ボタンから戦闘に入った。攻守の配置と部隊は作品のものを使用。野戦の設定が180秒であることを確かめ、試遊中の拠点データだけを2秒にした。

| 勢力 | 野戦で守備側が保持した拠点 | 生存兵の帰還先 | Enterで戻った後に画面に出た台詞 |
|---|---|---|---|
| 汐杭の舟組 | 葦の渡り | 古舟溜 | 櫂のサヤ「満ち潮だ。これ以上は浅瀬に残れない。」 |
| 岬守の烽火隊 | 火打ち原 | 消え灯の詰所 | 灯守のトウマ「霧が降りる前の刻限だ。火打ち原を離れよう。」 |

両方とも戦闘画面の更新が60刻みに達して防衛勝利を表示した。Enterはビューポートにキー入力を送り、戦略側の結果を閉じた。攻め側各隊の生存兵を戦場で数え、帰還後の人数・配置・行動済み状態と照合した。各勢力の台詞から「時間切れ。生存者は出撃元へ帰還した。」に進み、章を閉じて戦略画面に戻れた。

## 試験結果

WindowsのGodot 4.7.2で実行。作業用のユーザーデータフォルダーを使用した。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 専用試験、ヘッドレス | 36 | 0 |
| 専用試験、1920×1080・OpenGL実描画 | 36 | 0 |
| 変更範囲検査 | 2 | 0 |

```powershell
& $godot --headless --path prototypes/09_strategy --script res://tests/check_returning_tide_field_timeout.gd
& $godot --windowed --resolution 1920x1080 --rendering-driver opengl3 --path prototypes/09_strategy --script res://tests/check_returning_tide_field_timeout.gd
```

## 手で確かめる方法

1. 作者画面で `returning_tide_campaign.json` を開く。試験を短くする場合は、作業用コピーの葦の渡りと火打ち原の制限時間を2秒にする。
2. 試遊で勢力を選び、最初の章から野戦に主力2隊を出す。「戦う（戦闘画面へ）」を選び、防衛勝利の表示を待つ。
3. Enterで戦略画面へ戻り、攻め側の2隊と拠点の所有者を確認して戦闘結果を閉じる。勢力専用の台詞と帰還の結末を読み、もう一方の勢力でも試す。

攻城戦の時間切れ、別PCでの実行、保存枠からの再開はこの試験の範囲外。

## 実装コミット

- `4d27c21` 返し潮の両勢力で野戦の時間切れから帰還の台詞まで確かめる

```scope
allow: prototypes/09_strategy/tests/check_returning_tide_field_timeout.gd
```
