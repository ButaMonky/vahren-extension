# 技と演出の機能対応表の初版

調査元は手元にあった『新約迫真戦記―ほのぼの神話』ver0.67の調査用コピーと、ヴァーレントゥーガの同梱資料。配布ZIPは読み取り専用で扱った。独自の機能と見本の設計に利用する。

`script` 以下のDAT 590ファイルを走査し、コメントを除いた行で `func` に現れた値を数えた。この集計は継承、同じ設定の再定義、未使用の設定を解決しておらず、技の種類数や実際の発動回数を表さない。各設定の詳細な挙動にはプレイでの裏付けが必要。

| 観察した設定 | 本作で作る独自の見本と確認方法 | 状態 |
| --- | --- | --- |
| `sword` | 発動時の終点を固定する槍。動く相手に外れ、溜めでは当たらない | 本作のエディターと実戦を確認 |
| `missile`、`speed`、`range`、`homing` | 射程と速度がある追尾弾。対象が動く場合や消失する場合を試す | 本作のエディターと戦闘試験を [#178](https://github.com/ButaMonky/vahren-extension/pull/178) と後続の試験で確認。元作品の細かな障害物の扱いは未確認 |
| `rush`、`rush_interval`、`next`、`next2` | 三連射と着弾後に別の効果を作る技。間隔と発生順を試す | 本作の固定範囲で複数回作用する技と、4弾種の連射を通常戦闘で確認。着弾から別の技を発生させる設定が残る。[PR #184](https://github.com/ButaMonky/vahren-extension/pull/184) [PR #208](https://github.com/ButaMonky/vahren-extension/pull/208) |
| `ray`、`bom` | 通過した敵に順に当たる弾と、固定の円で複数の敵に当たる技 | 本作の貫通弾と範囲技は制作・通常戦闘を確認。飛ぶ時間のない光線と弾からの派生は今後。[PR #180](https://github.com/ButaMonky/vahren-extension/pull/180) [PR #188](https://github.com/ButaMonky/vahren-extension/pull/188) |
| `summon` | 味方を呼ぶ技。出現セル、足場、上限、戦闘終了時の扱いを試す | [#181](https://github.com/ButaMonky/vahren-extension/pull/181) で本作のエディター・通常戦闘・戦闘後の集計を確認 |
| `heal` | 射程内で体力を最も失った味方を選んで回復する。最大体力で止める | 本作で設定、対象の優先順、実戦の数値表示を確認。[PR #192](https://github.com/ButaMonky/vahren-extension/pull/192) |
| `status` | 命中で状態を付け、重複と解除を試す | 設定を確認。元作品の詳細な動作は未確認。本作は対応する攻撃技に毒・冷えや作品で作った効果を割り当て、通常戦闘で耐性50%による半減を確認。[既存の効果](https://github.com/ButaMonky/vahren-extension/pull/198) [作品内の効果](2026-12-03_scenario-effects.md) |
| 本作の追加見本 | 外周で跳ね返る弾、近くの敵へ飛び移る連鎖弾、足元に設置して繰り返し当たる技 | 保存と通常戦闘を確認。[PR #200](https://github.com/ButaMonky/vahren-extension/pull/200) [PR #204](https://github.com/ButaMonky/vahren-extension/pull/204) [PR #206](https://github.com/ButaMonky/vahren-extension/pull/206) |
| `charge`、`gun_delay`、`delay` | 溜めの発動・中断、移動しながらの技。再生目盛りと実戦の時刻を照らす | 本作では溜め・硬直と標的消失時の中断を確認。元作品の設定の詳しい意味と、移動しながらの技は未確認。[PR #208](https://github.com/ButaMonky/vahren-extension/pull/208) |

本作の人材に武器・防具・装飾品を割り当て、同じ兵種の別の隊長や配下と比べて、装備した本人だけが補正を受けることを確認した。[初期装備](2026-12-03_scenario-equipment.md)

調査用の `Vahren.exe` に Windows 7 互換モードを設定し、起動と読み込み画面まで確認した。

## 映像制作ツールから取り入れる操作

| 分野 | 参考にした資料 | 本作で確かめる操作 |
| --- | --- | --- |
| Mohoの骨・メッシュ | [公式講座](https://moho.lostmarble.com/blogs/news/learning-moho-from-beginner-to-expert-a-free-course-created-by-the-moho-team-and-chad-troftgruben)、[四隅](https://www.youtube.com/watch?v=TqvUq85FHMg)、[骨に連動する補正](https://www.youtube.com/watch?v=eQGLqROjatU) | 布の一部を固定し、3×3のピンで形を曲げて2本の骨の影響度を調整する。戦略と戦闘の演出、部隊の通常描画で確認。[格子](2026-12-03_motion-mesh-pins.md) [通常戦闘](2026-12-03_battle-mesh-pins.md) [影響度](2026-12-03_motion-mesh-weights.md) |
| ポーズと口の形 | [手先・足先の編集](2026-12-03_motion-ik.md)、[口の形を演出で使う](2026-12-03_cutscene-mouths.md) | 手先から2本の回転キーを作り通常戦闘で確認。目などの表情を保って口を動かし、作品の移動後も戦略と戦闘中の演出で確認 |
| After Effectsの合成 | [合成・描画順](https://helpx.adobe.com/after-effects/desktop/work-with-compositions/precomposing-and-nesting/precomposing-nesting-pre-rendering.html)、[トラックマット](https://helpx.adobe.com/after-effects/using/track-mattes-and-traveling-mattes.html) | 本作では立ち絵が枠の上に重なる表示と、背景・立ち絵を描いてから指定範囲だけ白黒に変える操作を確認。立ち絵の影絵は [#201](https://github.com/ButaMonky/vahren-extension/pull/201) で確認。演出を別の場面へ1本の帯として重ね、元の変更、音、巻き戻し、戦闘での持ち運びを確認。[演出の参照](2026-12-03_cutscene-compositions.md) 立ち絵・演出を四角・楕円・PNGの透明度で切り抜き、位置をキーで変更できる。[演出のマスク](2026-12-03_cutscene-masks.md) 一部を波で揺らし、タイムラインの時刻に合わせて再生する水面の例を確認。[水面のゆがみ](2026-12-03_cutscene-distortion.md) 明るい色を周囲ににじませる発光を足し、水門の灯火を時刻で変えられることを確認。[発光](2026-12-03_cutscene-glow.md) [PR #186](https://github.com/ButaMonky/vahren-extension/pull/186) [PR #191](https://github.com/ButaMonky/vahren-extension/pull/191) |
| 時間操作と描画の負荷 | [After Effectsの時間操作](https://helpx.adobe.com/after-effects/using/time-stretching-time-remapping.html)、[Godotの画面読み取り](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)、[粒子](https://docs.godotengine.org/en/stable/classes/class_gpuparticles2d.html) | 既存の帯・キー・コマ表を共用。映像とゲームの判定を同じ時刻で下見し、巻き戻した状態も一致することを別々に確認。1920×1080で連続ドラッグ中の遅いフレームを測る |

「粒子」トラックを、見本「灯のともる街」のランタンに使用。放出中の粒は秒を戻しても同じ位置に戻る。戦略・戦闘で同じ演出を使える。[試験と計測](2026-12-03_cutscene-particles.md)

対応表の設定名は機能を調べる手掛かりで、本作のデータ形式は個別に決める。
