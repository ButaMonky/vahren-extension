# ISSUE-1137 戦場演出の文字粒子が使う同梱書体の修復

- 担当 Codex。起点 `3e8d15e3`、枝 `codex/1137-battle-gpu-font-repair`。親 #1137・#1160。関連 #1519、先行 #1530。
- 文字粒子帯の書体を同梱して移設し、同梱ファイルの破損を通常の作品検査で見つける。該当帯と書体欄へ案内し、作者画面の素材選択で差し替え、再検査・別名保存・再配布する。
- 旧フォルダーと差し替え元が無い状態で、再配布の地図を使う通常戦闘で文字粒子を再生する。同梱書体のハッシュ、文字列、表示される粒を実描画で照合する。
- 成果物は専用受入試験と報告書。実フォントファイルは配布せず、試験内で生成するか、試験機材内にある書体を使う。既存製品・既存作品・既存試験は対象外。

```scope
allow: prototypes/09_strategy/tests/editor_issue_1137_battle_gpu_font_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1137_battle_gpu_font_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1137-battle-gpu-font-repair.md
```
