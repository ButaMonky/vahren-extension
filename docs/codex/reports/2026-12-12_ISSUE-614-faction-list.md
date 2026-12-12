# #614 勢力の画面：左の一覧・複製・遊べる勢力の表示

- 担当：Claude
- 起点：4d93063d（origin/prototypes-02-09）
- ブランチ：claude/faction-editor-list-614

## 起点で済んでいたこと（作り直していない）
- 窓 約860×470、「行動順の値」（毎月の乱数のばらつきの説明つき）・「初期のお金」・「中立」・「休眠」・関係・旗と紋章・説明の欄。
- 「削除…」と確認の窓（使っている所の件数を出し、使われている間は削除しない）。

## 残っていたこと
1. 勢力を選ぶのが選択欄（OptionButton）で、全体を見渡せなかった。人材・技・装備の画面は左に一覧がある。複製もなかった。
2. 「遊べる勢力」が画面で分からなかった。Issue は保存する `player` を想定していたが、起点では `player` は開始時に strategy_main.gd の `_start_new` が選んだ勢力で上書きする実行時の印（core.gd の `player_faction()` が読む）で、作者が決める値ではない。

## 変えたこと
- 窓を左・中・右の三列（約1100×470）にした。左に「作品の勢力」の一覧（ItemList、地図の色の印つき、ツールチップに名前とID）、その下に「勢力を足す」「複製」「削除…」。中に名前・色・本拠地・指揮役・行動順の値・初期のお金・中立・休眠、右は従来の旗・紋章・説明・関係。一覧の名前（StrategyFactionList）は変えていない。
- 「複製」：選んだ勢力の設定を写した勢力を一覧の最後に足し、選んだ状態にする。
  - 写すもの：色・行動順の値・初期のお金・中立・休眠・旗・紋章・説明（と、将来足される知らない項目）。
  - 写さないもの：本拠地（capital は空にする。拠点は元の勢力の持ち物）、最初の指揮役（leader_person。人材は元の勢力の所属）、player（開始時に決まる実行時の印。写すと「遊ぶ勢力」の印が二つになる）。拠点・人材・開始イベント（intro_events は勢力IDの鍵）・初期の関係（faction_relations は相手の勢力と共通の行なので、写すと相手側の関係も増える）は元の勢力のまま触らない。複製は新しく足した勢力と同じく、どこからも使われていない状態で始まる。
  - ID は「元のID_copy」、重なれば「_copy_2」「_copy_3」…。名前は「○○（複製）」（人材・技の画面の複製と同じ言い方）。
- 「遊べる勢力」は保存する欄を足さず、読むだけの表示（StrategyFactionPlayable）にした。決め方は遊ぶ人が勢力を選ぶ画面（strategy_main.gd の勢力の一覧、portable_game.gd の操作対象の検査と同じ）：中立でも休眠でもない勢力が選べる。
  - 中立：「いいえ　中立なので、遊ぶ人は選べません。」
  - 休眠：「いいえ（開始時）　休眠なので、章の途中で登場します。」
  - それ以外：「はい」。拠点を持っていなければ「はい（拠点がまだありません）」と出す（作品の検査が「拠点を指定してください」と注意する場合と同じ）。
  - 中立・休眠を切り替えるとすぐ表示が変わる。ツールチップで、保存する値ではなく中立・休眠と拠点の持ち主から決まることを書いた。
- 保存の形（factions の各項目）は変えていない。`player` の欄も足していない。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/scenario_faction_editor.gd
- prototypes/09_strategy/tests/editor_faction_list.gd（新規）
- 一覧が ItemList になったための最小の追従：tests/editor_faction_fields.gd・editor_faction_identity.gd・editor_dormant_faction.gd（型の指定）、check_strategy_project_inspector.gd（`selected == 1` → `is_selected(1)`）、check_strategy_new_project.gd と editor_blank_project_campaign.gd（一覧から名前で選ぶ `_pick_listed` を足した）、check_issue_1169_blank_event_release.gd・editor_returning_tide_geography.gd・editor_returning_tide_author_roster.gd（`_pick_listed` を呼ぶ）。

## 試験（Linux、xvfb 1920×1080）
- editor_faction_list（新規）：起点 成功 1、失敗 1（一覧・複製・遊べる勢力の表示がない）→ 修正後 成功 28、失敗 0。窓を開き、左の一覧に全勢力が色の印つきで出る、一覧をクリックして選ぶ、行動順の値・初期のお金・中立を直す、遊べる勢力の表示と理由、複製（写すもの・写さないもの・重ならないID）、確認の窓から複製を削除、保存して開き直し、同じ変更を当てた作品と全体を比べてほかが変わっていないことを確かめる。
- 起点と修正後で同じ結果：editor_faction_fields 21/0、editor_faction_identity 22/0、editor_dormant_faction 20/0、check_strategy_project_inspector 32/0、check_strategy_new_project 23/0、check_dormant_faction 15/0、check_issue_1169_blank_event_release 127/0、editor_blank_project_campaign 62/0、editor_returning_tide_geography 68/0、editor_returning_tide_author_roster 249/0。
- editor_strategy_author_menus は起点でも 成功 12、失敗 10（データのメニューの並びの検査など。この変更とは関係ない）。
- gdlint：変えたファイルの指摘は起点にもある2件だけ（既存の長い行と重複した preload）。

## 未確認
- Windows 実機での見た目。
- 自動の折り返しのラベルは窓を開く前の幅0で縦に伸び、窓が画面の高さいっぱいになったので、遊べる勢力の表示は改行を文に入れて折り返しを使わない形にした。
