# #1288 試遊で戦闘を挟んでも未保存の作品編集を失わない

- 原因：試遊中の作品・持ち運び情報・未保存の印を戦略画面（strategy_main）の変数に持っていた。戦闘へ行くと戦略画面の場面が作り直され、これらが空になった。
- 修正：3つの値を Bridge（場面をまたいで残る）に置き、strategy_main は読み書きだけ転送する。別の作品へ移る `select_game_profile` では預かりを捨てる。
- 試験：新規 `tests/check_workshop_battle_return.gd` 成功4、失敗0。既存 check_workshop_trial_return 39、check_strategy_map_editor 6、check_strategy_save_conflict 22（すべて失敗0）。
- 未確認：Windows 実機での戦闘シーンを通した往復（場面の作り直しを再現する試験で代替）。
- #1265 は #1264 で対応済み（手動セーブも戻り値を確認し、失敗時は成功ログを出さない）。Issue は未クローズ。
