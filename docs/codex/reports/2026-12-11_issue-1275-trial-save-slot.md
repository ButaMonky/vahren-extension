# #1275 制作の試遊で F5 すると、通常プレイのクイックセーブを上書きする

## 直したこと
- 制作の［試遊］で始めたゲームは、保存を **試遊用の枠**（`user://trial_saves/<区分>/`）に置く。通常プレイの枠（`user://saves` など）は変わらない。F5・手動セーブ・戦闘中のセーブ（どれも `Bridge.save_path` を使う）が同じ扱いになる。
- 試遊の F5 では「試遊用の枠にすばやくセーブしました…通常プレイのセーブは変わりません」と出す。試遊中のセーブ・ロード一覧には「試遊用の保存枠です」と出す。
- タイトルの［標準のシナリオへ］・ゲームの一覧から作品を選ぶ・同梱見本を遊ぶ・ゲームの区分を切り替える、で通常の枠に戻る。

## 変えたファイル
- `scripts/bridge.gd`（`trial_play` と `TRIAL_SAVE_DIR`）
- `scripts/strategy/strategy_main.gd`（試遊に入る・出る所、F5 の知らせ、一覧の説明）
- `tests/check_trial_save_slot.gd`（新しい試験）

## 試験
check_trial_save_slot 7/0、check_strategy_workshop 6/0、check_game_save_profiles 13/0、check_save_interruption 12/0、editor_active_battle_save 20/0、check_portable_scenario 27/0、editor_blank_project_campaign 62/0、editor_campaign_result_cinematics 109/0 ほか試遊を使う試験36本。
落ちたもの（check_authored_city_bridge 15/2・editor_marsh_guardian_loop 24/1・別プロフィールを使う試験）は本線でも同じ。
