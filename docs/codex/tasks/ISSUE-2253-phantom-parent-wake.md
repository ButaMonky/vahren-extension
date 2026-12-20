# ISSUE-2253 残像付きカットインの親絵の入場透明度

担当3番。起点 b9ecddcdd1d329eb3f996fd22665fa8337f40603。ブランチ dot/2253-phantom-parent-wake。
管理記録：#2253 comment-7880507242 / #228 comment-7880507389。

対象は切り出した実配備技 hk_sakenomiga_heaven#sakenomiga_heaven の親画像だけ。元技・画像名・元定義文字列の完全一致、既存 vt_chain が厳密な true、type 1・画像あり・残像3・wake 30 を条件とする。親絵の入場αだけをフレーム 0/1/5/10/20/29/30 で 0/9/43/85/170/247/255 にする。以後の画面出力・親位置・残像・停止と解除・別カットイン・音・発火・HPは変えない。無印・誤型・対象識別子や設定違いは旧動作。旧セーブや実配備、画像、DLLには触れない。

合成画像、Windows通常描画経路の左右実GPU、手動発動・自然発動でのHP、非発動対照を区別する。原作は0.67の親透明度更新の局所実命令で、全体の実ゲーム映像との一致は受入対象外。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_cutin.gd
allow: prototypes/09_strategy/tests/check_issue_2253_phantom_parent_wake.gd
```
