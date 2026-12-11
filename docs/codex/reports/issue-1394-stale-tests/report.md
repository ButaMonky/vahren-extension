# #1394 見本・制作まわりの試験5本を今の仕様に合わせる

## 結論
Linux の全試験で「既知の失敗」だった見本・制作まわりの試験 20 本を仕分けました。製品の不具合はありませんでした。後の仕様変更に試験が追いついていなかった5本を直しました（合格の基準は下げていません）。

## 直した試験
| 試験 | 古くなった理由 | 直し方 | 結果 |
|---|---|---|---|
| editor_returning_tide_title | #1288 で試遊中の作品が Bridge（場面をまたいで残る置き場）に残るようになった | 標準のタイトルを開く前に `bridge.clear_workshop_hold()`（起動し直したときと同じ状態） | 32/0 |
| editor_harbor_portable_siege_resume | PR #608 で親の試験に同名の `_sent` が足され、構文エラー | 子の変数を `_siege_sent` に改名 | 構文エラーが消えた（受け取り・確認は別プロセス・別の場所が要る試験なので、引数なしでは従来どおり失敗） |
| editor_authoring | イベント追加は `add_event()` が選択まで行う形になった | 画面の［追加］と同じ `gimmick.add_event()` を使う | 34/0 |
| editor_fort | #808 で名前のない地図は保存時にファイル名が名前になる | 名前が付くことを確かめ、名前以外は移動後と同じか、再読込で保存時と一致するかを確かめる（確認は1件から3件に） | 失敗0 |
| editor_chapter_person_standing | #846 で既存の人材は打ったその場で反映し［適用］を隠す | ［適用］を押す条件を外し、値（戦功1・信用2）が入ったことを確かめる | 15/0 |

`.github/known-test-failures-linux.txt` から、直った4本（returning_tide_title・authoring・fort・chapter_person_standing）を外しました。

## そのほかの仕分け
- editor_harbor_lua_chapters：`-- case=west` / `-- case=east` と空のプロフィールが要る試験。空の `XDG_DATA_HOME` で east 25/0、west 40/0（コード変更なし）。
- editor_harbor_defeat_routes・editor_harbor_field_and_siege・editor_returning_tide_cross_host・editor_registered_game・editor_campaign_result_cinematics・check_returning_tide_f5・check_returning_tide_portable_f5：別プロフィール・別プロセス・描画つきが前提で、引数なしでは環境の都合で失敗。
- editor_chapter_add_road・editor_chapter_retreat_routes：Lua 欄の用例（案内）の確認で失敗。案内は後回しの方針なので今回は触れていない。
- 通った試験：editor_chapter_fortification 20/0、editor_person_campaign_entry 20/0、editor_defender_manual_retreat 20/0、editor_trial_named_person、check_authored_scenario_roundtrip 54/0、check_bundled_save_guard 48/0、check_campaign_result_resume 20/0、editor_active_battle_save 20/0。

製品のコード、戦闘、イベントエディター、演出エディターは変えていません。
