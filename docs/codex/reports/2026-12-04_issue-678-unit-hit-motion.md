# #678 被弾の動きを制作画面から実戦へ渡す

「ボーン・動き」で「被弾」を選び、動きの長さと骨のキーを編集して保存できる。「兵種と配属」の下見でも「被弾」を選べる。戦闘でダメージを受けて生き残ったユニットは設定した動きを1回再生し、終わると待機・歩きに戻る。再び被弾した場合は先頭から再生する。発動中の槍突きの描画は優先する。

既存の戦闘通知を読み、描画側で姿勢を選ぶ。1描画に複数の計算刻みが入っても通知を受け取る。被弾クリップがない作品では追加の通知取得は発生しない。ネイティブコード、戦闘の計算、地図の読み書き、保存形式の変更はない。

![被弾の動きを0.24秒に設定して下見する](images/unit-hit-motion-authoring.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 被弾の制作・再読込・戦闘・描画バッチ（Windows Radeon OpenGL 1920×1080） | 9 | 0 |
| 既存の戦闘モーション | 6 | 0 |
| 既存の実戦の歩行切り替えと槍突き | 12 | 0 |
| 既存の待機・歩きの切り替え設定 | 7 | 0 |

制作画面から被弾の欄を開き、尺を編集して保存した。試験用の骨のキーは自動で入力した。保存したファイルを「水路の街・槍兵の試戦」の敵側隊長に割り当て、実際の命中で対象に被弾が始まり、同じ時刻の通常姿勢と描画バッファが変わり、尺の終わりに解除されることを確認した。

倒れる動きは残作業。死亡したユニットは現在のネイティブ描画バッチで除外されるため、機能を足す際は、倒れるクリップを持つユニットの部品だけを再生中に描画バッチへ通す対応が必要。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-678-unit-hit-motion.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/unit-hit-motion-authoring.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/rig_battle_view.gd（許可：prototypes/09_strategy/scripts/rig_battle_view.gd）
OK  prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd（許可：prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/editor_motion_hit_reaction.gd（許可：prototypes/09_strategy/tests/editor_motion_hit_reaction.gd）
結果：OK 7 件、NG 0 件
```
