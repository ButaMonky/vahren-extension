# #643 「返し潮の灯台」野戦地図

作業場所 C:/Users/Saito/AppData/Local/Temp/vahren-tide-field-maps。枝 codex/tide-field-maps。着手 b7f1a5d。人材データ #692 の取り込み後に a7c12b0 を取り入れて試験した。

| 地図 | 確認結果 |
|---|---|
| 葦の渡り | 72×46マス。西の攻め口、東岸の守りを設定。浅瀬が二か所あり、下流側は土の道から渡りに入れる |
| 火打ち原 | 72×46マス。東の攻め口、西の守りを設定。岩場の丘の間に広い平地と道がある |
| 保存・検査 | 両方とも地図検査の指摘0。書き出したJSONを読み直して地形・高さ・配置区域が一致 |
| 戦闘 | #692 の人材・兵種・技を使用。設定した配置区域から始まり、主力2隊は勝利、伝令1人は敗北した |
| 画面 | 1920×1080の実際の戦闘画面で、それぞれの地形と攻守の初期位置を確認 |

| 地図 | 主力の出撃 | 伝令のみ |
|---|---|---|
| 葦の渡り | 682刻み、攻め勝利、15対0 | 425刻み、守り勝利、0対8 |
| 火打ち原 | 625刻み、攻め勝利、14対0 | 326刻み、守り勝利、0対8 |

専用試験は成功16、失敗0。種643で戦闘計算を行った。新しい関数や実装の変更はなく、地図形式は既存のvahren-map版1を使う。

- マップエディターで「葦の渡り」か「火打ち原」を開く。
- 配置区域で攻め口と守りを見る。地図検査を実行する。
- 試験戦闘で地形と両軍の初期位置を確認する。

[葦の渡り](images/field_reeds_w.png) ／ [火打ち原](images/field_flat_e.png)

このPRは野戦2枚。ひとつの作品への組み込み、地図の変化、城の浮上と攻城、章の結果の一連の確認は #643 に残る。

```scope
allow: prototypes/09_strategy/data/maps/field_reeds_w.json
allow: prototypes/09_strategy/data/maps/field_flat_e.json
allow: prototypes/09_strategy/tests/check_tide_field_maps.gd
allow: docs/codex/reports/images/field_reeds_w.png
allow: docs/codex/reports/images/field_flat_e.png
allow: docs/codex/reports/2026-12-04_ISSUE-643-field-maps.md
```
