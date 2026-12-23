# 演出の画面を通る試験5本の失敗（2026-12-23）

製品の後退は見つからず、5本とも「意図して変えた画面や挙動に試験が追いついていない」または「時間切れ」だった。製品コードは変えていない。

| 試験 | 原因 | 直し方 |
| --- | --- | --- |
| editor_returning_tide_authored_endings | 素材欄などが「その他 → 補助操作バーを表示」に移った（#1641）。位置の欄が画面中央を0にした（#2459） | 作者と同じメニューを開き、欄の数値に直して入力する |
| editor_campaign_result_cinematics | 上と同じ。新しいテキストの揃えが左寄せ[上]になった（#1644） | 揃えの欄で中央揃え[下]を選ぶ |
| check_issue_1169_blank_event_process_resume / profile_transfer | 「＋テキスト」が補助操作バーに移った（#1641） | 共通の手順でバーを開く |
| editor_portable_play_save_assets | 画面なしの描画は遅く、人物紹介が13秒で終わらない。古いセーブは新しい版の台本で続く（#1130） | 待つ上限を60秒にし、拠点の数とF5の版の期待を #1130 に合わせる |

確認（Godot 4.7.2、`xvfb-run`、`--rendering-driver opengl3 --audio-driver Dummy`）：
authored_endings 574/0、result_cinematics 121/0、portable_play_save_assets 93/0、process_resume 129/0、profile_transfer 145/0、blank_event_release 127/0、blank_project_campaign 62/0。
