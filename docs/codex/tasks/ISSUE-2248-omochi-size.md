# ISSUE-2248 Omochiの初期表示寸法

担当3番。起点 c9fd9d9e35fd653591ce5a4468502941fc373bb9。ブランチ dot/2248-omochi-size。
管理登録: #2248 comment-7880356237 / #228 comment-7880356484。管理仕様は別コミット。

対象は完全一致の hk_sp_omochi#sp_omochi の既存描画設定のみ。既存描画時計を再利用し、開始幅128→64など原作相当へ。getterなし／対象行なしは元寸法。追加の寿命キャッシュ・共有戦闘設定・素材・セーブ変更なし。現在のRU光線・dtswkを回帰し、発生・子弾・寿命・位置・当たり・HP不変、Windows実描画と素材なし回帰を再確認。NativeやDLLは変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/tests/check_issue_2248_omochi_size.gd
```
