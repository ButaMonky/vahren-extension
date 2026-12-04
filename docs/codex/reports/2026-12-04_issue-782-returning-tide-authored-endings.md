# 作業報告：空から制作した「返し潮の灯台」の両勢力を結末まで遊ぶ

- 仕様：Issue #782（親 #758・#643）。担当 Codex。
- 作業枝：`codex/returning-tide-authored-endings`。起点：`0db186f`。
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

空の作品から制作画面で組み立てた地図・人材・技・10章80場面を作品フォルダーに書き出した。別フォルダーへ移動し、元の背景画像を元の場所から外した後、タイトルの制作画面から配布用の作品を開き「試遊」した。両勢力で野戦に勝ち、街の名前、山道、最初の指揮役・支配拠点・人材が台本どおりに変わった。途中で空きセーブ枠に保存し、読み込み後に城の浮上へ進んだ。片方は浮上演出を再生、もう片方は「次へ」で省略し、双方で選んだ桟橋と城の守備隊が公開された。

| 勢力 | 野戦決着 | 攻城の門破壊 | 入城 | 攻城決着 | 結末 |
|---|---:|---:|---:|---:|---|
| 汐杭の舟組 | 682 | 407 | 475 | 1274 | 到達 |
| 岬守の烽火隊 | 625 | 454 | 541 | 1691 | 到達 |

数字は戦闘の刻み。設定値として固定せず、攻め手が勝利し、門を壊してから入城することを確かめた。

![配布用の作品を開き、岬守の烽火隊の固有の結末へ到達した](images/2026-12-04_issue-782-returning-tide-authored-endings.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 制作・移設から両勢力の結末まで、ヘッドレス | 567 | 0 |
| 同じ通し試験、Windows・1920×1080、画面記録込み | 568 | 0 |

- 変更は専用試験と報告書。製品コード、戦闘・地図の読み書きは変更していないため、照合値7本の個別実行は対象外。
- 再制作した作品では両勢力の勝利経路を実戦で通した。敗北・撤退・時間切れは再制作の接続を #781 で照合し、同梱見本の実戦は #705〜#707 で確認済み。別PCでの再開はこの作業では未確認で、#676 の範囲。

## 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-782-returning-tide-authored-endings.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-782-returning-tide-authored-endings.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_authored_endings.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_authored_endings.gd）
結果：OK 3 件、NG 0 件
```
