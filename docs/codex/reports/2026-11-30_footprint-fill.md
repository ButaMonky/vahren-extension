# 地図の形で外周に足す地形と高さ

## まとめ

「高さ」→「地図の形」の道具の設定で、外周に足す地形と絶対高度（0〜255）を選べる。初期値は草地とその地図の海面。以前はこの2つが拡張処理に固定されていた。すでに消した足場を戻すと、そのマスが持っていた地形と高さが戻る。

![外周に砂浜と絶対高度37を設定し、右端に足場を足した地図](images/footprint-fill.png)

## 確認

| 操作 | 結果 |
| --- | --- |
| 画面で砂浜・37を選び、地図の右外をクリック | 新しい足場の地形は砂、絶対高度は37。保存用の地図データを開き直しても一致 |
| 一層と複数層で砂・137を指定して拡張 | 地図と背景レイヤーに反映。既存の足場の消去・復元は元の値を保持 |
| 真上・斜めの2画面で連続拡張 | 高さ・地形の共有画像とミニマップが全再描画と一致。取り消し・やり直しも一致 |
| editor_footprint | 成功33、失敗0 |

起点 `7dcdcb4`。作業ブランチ `codex/footprint-fill-settings`。

変更範囲の確認

```text
OK  docs/codex/reports/2026-11-30_footprint-fill.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/footprint-fill.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/footprint_tool.gd（許可：prototypes/09_strategy/scripts/editor/footprint_tool.gd）
OK  prototypes/09_strategy/scripts/editor/resize_map.gd（許可：prototypes/09_strategy/scripts/editor/resize_map.gd）
OK  prototypes/09_strategy/scripts/editor/zoom_overview.gd（許可：prototypes/09_strategy/scripts/editor/zoom_overview.gd）
OK  prototypes/09_strategy/tests/editor_footprint.gd（許可：prototypes/09_strategy/tests/editor_footprint.gd）
結果：OK 7 件、NG 0 件
```
