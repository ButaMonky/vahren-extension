# ISSUE-2252 原作移植4部品の明示ゼロ寸法の描画

#228 comment-7880536818、#2252 comment-7880536652 の管理承認。起点 5ed55178f59a7938e922c9c39dc860bd1d801811。Babylon 3部品と眼弾1部品だけ、完全参照・絵名と既知の寸法・成長指定・方向・表示属性を検査する。一致時だけ解決後の部品コピーに既存の vt_authored_zero_size を付け、明示上書きを維持する。原寸への化けを防ぎ、正の寸法・旧2部品・他素材・Omochiの表示・座標・衝突・発火・HP・Native・旧セーブ・実配備は変えない。既存素材なし回帰で正対象4、負対照、未変更の既存表示を確認。公開に作品素材と生成データを含めない。統合は管理担当。

```scope
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/tests/classic_zero_body_test.gd
allow: docs/codex/reports/2026-12-20_ISSUE-2252-four-authored-zero.md
```

