# 1点を2本の骨で動かす影響度

## 1. まとめ

3×3の格子の各ピンに、2本の骨の影響を混ぜられる。0%は主骨、100%は副骨、途中では2本の骨がそれぞれ動かした位置の中間になる。再生時刻を合わせたまま横棒と数値で調節でき、布の固定した端から動く端まで、中央の動きをなだらかに変えられる。

![布の中央のピンを2本の骨に結んで影響度を調整する](images/motion-mesh-weights-studio.png)

## 2. 決めたこと

- 1点の影響度は副骨を0～100%で設定し、残りを主骨に割り当てる。結んだ骨を選び直しても組み立て時の位置を保つ。副骨に使っている骨を削除する前には付け替えを案内する。
- 動きの下見でも、選択中のピンと骨の組み合わせを変更できる。横棒の一連のドラッグは元に戻す一回で取り消す。つかんでいる途中の取り消しは、そのドラッグを終えてから元に戻す。列に適用すると骨と影響度をまとめて写し、各点の位置のずれは個別に保つ。
- 動きのファイルに任意の `blend` として保存する。従来のピンや重み0の点は従来と同じ結果になる。戦略・戦闘中の演出、戦場を動く部隊が同じ姿勢を評価する。
- 作業元 `6c364a9`、通常戦闘を確認した照合元 `6f7de34`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-mesh-weights-dec03`。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 影響度・旧データの読み取り・不正値 | 21 | 0 |
| 1920×1080の画面、横棒、数値、取り消し、保存・再読込 | 14 | 0 |
| 戦略・実際の戦闘中の演出、枠、前後ドラッグ、描画の色 | 26 | 0 |
| 戦場を動く部隊の4方向、重ね順、地形、継ぎ目、96体の表示 | 13 | 0 |
| 既存のリグ／四隅／九点の計算 | 21／16／12 | 0 |

同じ96体を配置し、1920×1080で画面の同期待ちを除く描画更新CPU時間を84フレーム測定。変形なしは中央値1.415ms・95パーセンタイル1.768ms、2本の骨を使う格子ありは中央値1.577ms・95パーセンタイル2.110ms。Godot 4.7.2 Compatibility、AMD Radeon。同じ描画時刻や姿勢は部隊間で共有する。

1. 「ボーン・動き」→「組み立て」で格子を作り、中央のピンを選ぶ。
2. 「2本の骨を混ぜる」をオンにし、副骨を選ぶ。左の固定したピンはそのままにする。
3. 「動き」に切り替えて骨を動かした時刻に合わせ、横棒で副骨の影響度を調整する。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_motion-mesh-weights.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/motion-mesh-weights-studio.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/motion_rig.gd（許可：prototypes/09_strategy/scripts/motion_rig.gd）
OK  prototypes/09_strategy/tests/check_motion_mesh_weights.gd（許可：prototypes/09_strategy/tests/check_motion_mesh_weights.gd）
OK  prototypes/09_strategy/tests/editor_battle_mesh_weights.gd（許可：prototypes/09_strategy/tests/editor_battle_mesh_weights.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_mesh_weights.gd（許可：prototypes/09_strategy/tests/editor_cutscene_mesh_weights.gd）
OK  prototypes/09_strategy/tests/editor_motion_mesh_weights.gd（許可：prototypes/09_strategy/tests/editor_motion_mesh_weights.gd）
結果：OK 10 件、NG 0 件
```
