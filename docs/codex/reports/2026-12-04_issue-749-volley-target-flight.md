# 作業報告：連射の途中で標的が動く・倒れる場面

- 作業者：Codex
- 仕様：Issue #749（親 #648）
- 作業枝：`codex/volley-preview-target-trajectory`
- 起点：`6e4c54c`（`prototypes-02-09`）
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`

## 1. まとめ

「下見の対象」で「射程外に出る」か「倒れる」を選び、再生位置を動かすと、標的と飛行中の弾の位置が見える。発射が取り消される刻み、硬直、最短再使用は下の帯に出る。設定は下見の間だけ有効。

| 項目 | 結果 |
|---|---|
| 移動後の飛行 | 追尾弾・連鎖弾は移動先を追う。貫通弾・跳ね返る弾は発射した向きから進む |
| 標的が倒れた後 | 追尾弾・連鎖弾は消える。貫通弾・跳ね返る弾は残る |
| 発射と同じ刻み | その発射は取り消し。先に出た弾は指定の刻みから影響を受ける |
| 時間移動と保存 | 戻すと同じ位置を再表示。技や地図のデータに下見の設定は書かない |

![倒れた標的と飛行中の貫通弾](images/2026-12-04_issue-749-volley-target-flight.png)

## 2. 変更したファイル

- `scripts/strategy/combat_skill_editor.gd`：試し場の表示と再生範囲を追加。
- `scripts/strategy/projectile_volley_preview.gd`：戦闘本体で弾を動かし、`sample(frame)` で標的と各弾の位置を読み出す。発射予定の刻みが標的の変化と重なる場合も、その弾は試し場に渡さない。
- `tests/editor_projectile_volley.gd`：全4種類の移動・死亡、同時刻の中断、巻き戻し、下見の保存への影響を確認。

## 3. 確認

Godot 4.7.2。作者画面は 1920×1080 で開き、選択欄と再生位置を操作して画像を確認。戦闘の試験は画面なしで実行。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| editor_projectile_volley.gd | 59 | 0 |
| check_projectile_volley.gd | 18 | 0 |
| check_homing_shot.gd | 18 | 0 |
| check_piercing_shot.gd | 13 | 0 |
| check_ricochet_shot.gd | 17 | 0 |
| check_chain_shot.gd | 15 | 0 |

全6本の終了コードは 0。ERROR、NG、leaked の出力なし。戦闘本体と地図の読み書きは変更していないため、照合値7本の個別実行は対象外。

## 4. 画面での確認手順

1. 戦略画面の「技を作る」で飛び道具を作り、「溜め・連射・硬直を設定する」をオンにする。
2. 「下見の対象」で「射程外に出る」か「倒れる」を選び、1発目と2発目の間に変化の刻みを置く。
3. 再生位置を前後へ動かし、青い使用者、赤い標的、黄色い弾と、発射・硬直の帯を見比べる。

## 5. 下見の条件

平らな試し場で、作者のLuaや味方、装備の戦闘中の効果を実行せず、一度の発動で標的が変わったときの弾の挙動を示す。標的は横方向へ一度だけ移動する。実際の戦場での発動・対象選択・地形との組み合わせは通常戦闘で確かめる。

## 6. 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-749-volley-target-flight.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-749-volley-target-flight.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/projectile_volley_preview.gd（許可：prototypes/09_strategy/scripts/strategy/projectile_volley_preview.gd）
OK  prototypes/09_strategy/tests/editor_projectile_volley.gd（許可：prototypes/09_strategy/tests/editor_projectile_volley.gd）
結果：OK 5 件、NG 0 件
```
