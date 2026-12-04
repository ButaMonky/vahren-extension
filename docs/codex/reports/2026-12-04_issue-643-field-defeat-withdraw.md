# 作業報告　#643 『返し潮の灯台』の野戦での敗北・撤退

- 開始点 `43b5fb8252f893e208b2fc2ba686aa5ad777888c`
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-tide-defeat-withdraw-643`
- ブランチ `codex/tide-campaign-defeat-withdraw`

## 結果

| 操作 | 汐杭の舟組・岬守の烽火隊で確認したこと |
|---|---|
| 野戦で敗北 | 伝令1部隊で野戦を始め、ネイティブ戦闘を決着まで進めた。Enter で戦略へ戻ると、防衛側が領有を保持し、敗北専用の会話と結末が表示された。 |
| 野戦から手動撤退 | 決着前に Enter を押した。サヤ・トウマの各7人が出撃元へ戻り、このターンの行動済みを保持し、撤退専用の会話と結末が表示された。 |
| 結果の引き継ぎ | 実戦結果を台本に渡し、敗北・撤退のどちらにも時間切れが記録されないことを確認した。 |

## 試験

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `check_returning_tide_defeat_withdraw.gd` 画面なし | 52 | 0 |
| 同、Windows 1920×1080、Radeon OpenGL | 52 | 0 |
| 変更範囲 | 2 | 0 |

作者画面・勢力選択・戦闘開始・結果と台本のボタンには画面の信号を送り、戦闘から戻る Enter はビューポートのキー入力を使った。再現性のために野戦の種は試験内で 643 に固定し、敗北試験の戦闘刻みは直接進めた。手動撤退は戦闘を一時停止したまま確認した。画面の結果ボタンは `閉じる [Esc]` であることを初回試験で確かめ、試験側の指定を修正した。レビューで、最初の撤退試験の伝令には配下がいないと分かり、7人を率いる隊長の部隊に切り替えた。

## 確認手順

1. 戦略地図の作者画面から『返し潮の灯台』を開き、試遊で勢力を選ぶ。
2. 初戦へ少数の部隊で出撃し、敗北する。別の試遊では決着前に Enter で撤退する。
3. 戦闘結果を閉じ、各経路の会話と結末を読み進める。

追加は `prototypes/09_strategy/tests/check_returning_tide_defeat_withdraw.gd` とこの報告書。試験の起動は Godot console に `--path prototypes/09_strategy --script res://tests/check_returning_tide_defeat_withdraw.gd` を渡す。画面なしでは `--headless` を、実描画では `--windowed --resolution 1920x1080 --rendering-driver opengl3` を加える。攻城戦からの敗北・撤退と、別PCでの確認はこの試験の対象外。
