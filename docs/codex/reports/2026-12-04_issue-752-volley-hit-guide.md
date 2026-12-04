# #752 標的が変化する追尾連射の命中確認

「技を作る…」で追尾弾の連射を有効にし、「下見の対象」を「射程外に出る」または「倒れる」に変える。「判定を重ねる」を有効にすると、実際に命中したコマに、着弾点を中心とする黄色い輪が出る。爆風を設定した技では輪がその半径を示す。

![18コマ目に射程外へ出た標的に、追尾弾が48コマ目で命中。移動後の標的を中心に黄色い輪が出ている](images/2026-12-04_issue-752-volley-hit-guide.png)

| 確認項目 | 結果 |
|---|---|
| 命中と爆風 | 標的が18コマ目に移動し、48コマ目だけ移動先に判定を表示。49コマ目で消え、「前のコマ」で48に戻すと再表示する |
| 標的の死亡 | 18コマ目に標的を倒すと、飛行中の弾が消えても命中扱いにならない |
| 作品の保存 | 表示の切替とコマの往復前後で作品の内容と保存したJSONが一致する |

`projectile_volley_preview.gd` は試戦の命中通知をコマごとに保持する。通常戦闘のF8ログと同じ種類の通知のうち、試戦の発射者から標的への直接命中だけを読む。最後の飛行コマを過ぎたら座標を保ち、命中は消す。`combat_skill_editor.gd` はこの試戦があるとき、その結果で判定と輪を表示する。`editor_projectile_volley.gd` は制作画面のコマ送りと保存を通して確認する。戦闘本体の変更なし。F8画面との比較は今回の試験に含めていない。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 修正前に追加した制作試験 | 58 | 1 |
| 制作・通常戦闘の試験、ヘッドレス | 67 | 0 |
| 制作画面、Windows OpenGL互換・1920×1080、画像保存込み | 63 | 0 |
| 既存の判定コマ試験 | 49 | 0 |
| 既存の実戦連射試験 | 18 | 0 |
| 変更範囲検査 | 5 | 0 |

確認用の設定は射程4マス、速度6マス/秒、飛距離12マス、爆風半径2マス、溜め0.2秒、連射間隔0.4秒。変更を18コマ目に指定し、48コマ目とその前後を比較する。

作業枝は `codex/volley-flight-hit-guide`。起点は `9d9834572319b08f4b59ccb8a4ba44c53042151f`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-dec04-volley-flight-hit-guide`。[対象 Issue #752](https://github.com/ButaMonky/vahren-extension/issues/752)

```scope
allow: prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd
allow: prototypes/09_strategy/scripts/strategy/projectile_volley_preview.gd
allow: prototypes/09_strategy/tests/editor_projectile_volley.gd
```
