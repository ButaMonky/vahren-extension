# 配置区域の隊列と守備

## 1. まとめ

マップエディターの配置区域で「横一列に並べる」と「持ち場を守る」を設定できる。城壁に弓兵を並べ、近接部隊は内側の通常の区域に並べる設定を画面だけで作れる。

![両方の設定を入れた配置区域を、真上と斜めで選んだ画面](images/deployment-behavior.png)

| 項目 | 結果 |
| --- | --- |
| 設定 | 攻め側・守り側の区域から、隊列と守備を別々に変更。地図切り替え用の「到着」では欄を表示しない |
| 二画面 | 真上と斜めで区域を作成。別の画面から同じ区域を選び、保存した設定を表示 |
| 履歴 | 隊列と守備を別々に元に戻せる |
| 書き出し | 戦闘用の地図を開き直しても設定が残る。弓兵は持ち場の区域を優先、近接は通常の区域へ配置 |

## 2. 変更したファイル

- `tool_deploy.gd` にスイッチを追加した。既存の `formation` と `hold` を使う。
- `editor_deployment_behavior.gd` で二画面、履歴、再読込、戦闘の配置処理を確かめる。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 配置区域の隊列と守備（1920×1080 二画面） | 10 | 0 |
| 区域・配置の二画面と試験戦闘 | 17 | 0 |

修正前の試験は設定欄が見つからず失敗した。修正後は書き出しを開き直し、実際に戦闘で使う配置処理へ渡した。この追加で地図の読み書きや戦闘計算のファイルは変更していない。

## 4. 画面で確かめる

1. 「区域・配置」から「配置区域」を開き、守り側の区域を作る。
2. 城壁に置く区域は「横一列に並べる」と「持ち場を守る」をオンにする。
3. 内側に通常の区域を置き、試験戦闘を開く。

開始時のコミットは `3ac77d3`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-authoring-roundtrip-dec03`。

## 5. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_deployment-behavior.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/deployment-behavior.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/tool_deploy.gd（許可：prototypes/09_strategy/scripts/editor/tool_deploy.gd）
OK  prototypes/09_strategy/tests/editor_deployment_behavior.gd（許可：prototypes/09_strategy/tests/editor_deployment_behavior.gd）
結果：OK 4 件、NG 0 件
```
