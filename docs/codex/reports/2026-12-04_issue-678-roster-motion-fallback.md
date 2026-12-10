# #678 兵種の下見で素材の欠落と代替を確認

「兵種と配属」で、動きが未指定の場合と、指定したファイルを読めない場合を区別する。向きを切り替えると、その向きで読めない部品画像の数を表示する。下見の説明にマウスを置くと、動き、兵種の画像、欠けた部品のパスを確認できる。

描けるボーンの部品がなければ兵種の画像を使う。部品を意図的に非表示にした姿勢の扱いは戦闘描画と同じ。既存の待機・歩き・槍突きと手前・奥の操作は引き続き使える。

![奥向きの部品画像を読めないため、兵種の画像を表示した下見](images/roster-motion-fallback.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 兵種の制作画面・OpenGL 1920×1080 | 15 | 0 |
| 戦略作品の人材の動きを通常戦闘に渡す試験 | 11 | 0 |

1. 戦略地図の「兵種と配属」で、ボーン・動きを持つ兵種を選ぶ。
2. 「向き」を変更し、下見の説明にマウスを置いて素材のパスを確認する。
3. 点検では奥向きだけ部品画像のない一時ファイルを使い、手前ではボーン、奥では兵種の画像になることを確認した。

被弾・倒れる動きの設定と通常戦闘での確認はこの作業の残り。戦闘側の処理や保存形式に差分はない。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-678-roster-motion-fallback.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/roster-motion-fallback.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd（許可：prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/editor_unit_roster_workspace.gd（許可：prototypes/09_strategy/tests/editor_unit_roster_workspace.gd）
結果：OK 4 件、NG 0 件
```
