# 技と演出の機能対応表の初版

調査元は手元にあった『新約迫真戦記―ほのぼの神話』ver0.67の調査用コピーと、ヴァーレントゥーガの同梱資料。配布ZIPは読み取り専用で扱った。独自の機能と見本の設計に利用する。

`script` 以下のDAT 590ファイルを走査し、コメントを除いた行で `func` に現れた値を数えた。この集計は継承、同じ設定の再定義、未使用の設定を解決しておらず、技の種類数や実際の発動回数を表さない。各設定の詳細な挙動にはプレイでの裏付けが必要。

| 観察した設定 | 本作で作る独自の見本と確認方法 | 状態 |
| --- | --- | --- |
| `sword` | 発動時の終点を固定する槍。動く相手に外れ、溜めでは当たらない | 本作のエディターと実戦を確認 |
| `missile`、`speed`、`range`、`homing` | 射程と速度がある追尾弾。対象の消失と壁の前後を試す | 設定を確認。実戦はこれから |
| `rush`、`rush_interval`、`next`、`next2` | 三連射と着弾後に別の効果を作る技。間隔と発生順を試す | 設定を確認。詳細の動作は未確認 |
| `ray`、`bom` | 一列を通る光と着弾地点に広がる効果。複数対象と一度だけの命中を試す | 設定を確認。詳細の動作は未確認 |
| `summon` | 味方を呼ぶ技。出現セル、足場、上限、戦闘終了時の扱いを試す | 設定を確認。実戦はこれから |
| `heal`、`status` | 味方の回復と一時的な効果。対象選定、重複、解除を試す | 設定を確認。詳細の動作は未確認 |
| `charge`、`gun_delay`、`delay` | 溜めの発動・中断、移動しながらの技。再生目盛りと実戦の時刻を照らす | 設定を確認。意味はプレイで検証する |

調査用の `Vahren.exe` に Windows 7 互換モードを設定し、起動と読み込み画面まで確認した。

## 映像制作ツールから取り入れる操作

| 分野 | 参考にした資料 | 本作で確かめる操作 |
| --- | --- | --- |
| Mohoの骨・メッシュ | [公式講座](https://moho.lostmarble.com/blogs/news/learning-moho-from-beginner-to-expert-a-free-course-created-by-the-moho-team-and-chad-troftgruben)、[四隅](https://www.youtube.com/watch?v=TqvUq85FHMg)、[骨に連動する補正](https://www.youtube.com/watch?v=eQGLqROjatU) | 布の一部を固定して形を曲げる。手で支点と影響度を直し、枠と人物を別々に変形する |
| After Effectsの合成 | [合成・描画順](https://helpx.adobe.com/after-effects/desktop/work-with-compositions/precomposing-and-nesting/precomposing-nesting-pre-rendering.html)、[トラックマット](https://helpx.adobe.com/after-effects/using/track-mattes-and-traveling-mattes.html) | 同じ動きを立ち絵とシルエットで使い、髪だけを枠の前に出す。水面にだけゆがみを適用する。効果の順と対象を指定する |
| 時間操作と描画の負荷 | [After Effectsの時間操作](https://helpx.adobe.com/after-effects/using/time-stretching-time-remapping.html)、[Godotの画面読み取り](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)、[粒子](https://docs.godotengine.org/en/stable/classes/class_gpuparticles2d.html) | 既存の帯・キー・コマ表を共用。映像とゲームの判定を同じ時刻で下見し、巻き戻した状態も一致することを別々に確認。1920×1080で連続ドラッグ中の遅いフレームを測る |

次は飛び道具で確認できる条件を絞り、軌道と発射時刻を試験で再現する。対応表の設定名は機能を調べる手掛かりで、本作のデータ形式は個別に決める。
