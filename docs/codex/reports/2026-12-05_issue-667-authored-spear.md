# 骨で作った槍突きを通常戦闘で確かめる（#667）

「ボーン・動き」で変更した槍を人材に割り当て、固定点の槍突きとして通常戦闘で確認した。基点は `8a0ab8a2`、作業枝は `codex/a09-completion`。製品コードの変更はなく、照合値7本の対象パスにも差分はない。

## 作り直す手順

1. 「ボーン・動き」で見本「工房の槍兵」を開く。「動き」を「槍突き」にし、「始点を置く」「終点を置く」と座標欄で始点 `[6, -3]`、終点 `[64, -24]` を設定する。
2. 「槍の伸び」の0.15秒のキーを選ぶ。0.32秒までのベジェ曲線のハンドルを `[0.25, 0.55, 0.82, 0.89]` にし、「名前を付けて保存…」で保存する。
3. 戦略地図の「人材の動き…」で人材 `pilot` に保存した動きを選ぶ。「技を作る…」で「槍突きを追加」し、射程4マス、判定半径0.2マス、動作0.78秒、判定0.32～0.40秒に設定して同じ人材に割り当てる。
4. 作品と素材をまとめて書き出し、別のフォルダーで「シナリオ.json」を開く。配布済みの [再現作品](issue-667-authored-spear.zip) でも、割り当てと戦場を制作画面から確認できる。

![保存直前の骨と槍の伸びの曲線](images/issue-667-spear-authoring.png)

## 通常戦闘の比較

移動元を利用できない状態で作品を開き直し、通常戦闘の編成が移動先の骨と技を取得することを確認した。比較用に平地の2部隊を同じ開始位置にそろえた。横移動の回では通常戦闘の無傷の押し出しを使い、発動後に相手だけを横へ1マス動かした。下見で決めた終点は戦闘では発動時の敵の座標に合わせ、縦方向の補正は保存した値を使う。

| 相手 | 発動時の固定点 | 命中時点の相手 | 命中 | 体力 |
| --- | --- | --- | ---: | --- |
| 静止 | (10.25, 7.5) | (10.25, 7.5) | 1 | 60.0 → 50.4 |
| 発動後に横移動 | (10.25, 7.5) | (10.25, 8.5) | 0 | 60.0 → 60.0 |

両方で槍の画像の描画バッファを照合した。0.233秒の穂先は足元から `(41.74726, -4.006978)`、0.333秒は `(44, -2)`。敵が横へ動いて射程内にとどまっても、穂先と判定の中心は最初の地点に向かった。

Godot 4.7.2、Windows、1920×1080。専用試験 `res://tests/editor_authored_spear_roundtrip.gd` は **成功 25、失敗 0**。再現作品のZIPには作者画面で開く作品と参照素材が入る。上の静止・横移動の比較配置と押し出しは専用試験で再現する。

``text
OK  docs/codex/reports/2026-12-05_issue-667-authored-spear.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/issue-667-spear-authoring.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/issue-667-authored-spear.zip（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_authored_spear_roundtrip.gd（許可：prototypes/09_strategy/tests/editor_authored_spear_roundtrip.gd）
OK  prototypes/09_strategy/tests/spear_motion_author_fixture.gd（許可：prototypes/09_strategy/tests/spear_motion_author_fixture.gd）
結果：OK 5 件、NG 0 件
``
