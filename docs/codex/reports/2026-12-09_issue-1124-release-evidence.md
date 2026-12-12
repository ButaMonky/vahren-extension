# #1124 完成根拠の対応表（初回照合・合格判定は保留）

対象：`prototypes-02-09` の `52a4fd6061b4d5252847fdb45399d0a10ea1a987`（開始時の取得済み本線と一致）。作業枝 `codex/release-evidence-matrix-review`、専用クローン `Dot専用の隔離作業コピー`。#639 の棚卸し基準 `e96a3348`／後段の基準 `10300b1b` の結果はこの SHA の合格に数えない。浅いクローンのため、本線の全差分履歴ではなく対象ツリーと既存報告を照合した。変更はこの報告のみ。製品・試験コードは変更していない。専用クローンで Godot が生成・更新した .import / .uid（追跡中 .import 476件、未追跡 .import 62件、.uid 654件） は成果物ではなく、ステージしていない。

## 1. 対応表

#639 末尾の7作業領域を、#1124 の成果物に合わせて以下の6受入軸に整理した。試験名の基準ディレクトリは `prototypes/09_strategy/tests/`。**ファイル確認**は対象 SHA に検査コードがあることだけを表し、実行成功・手動確認とは別。

| 受入軸／#639 の領域 | 作者操作・対象作品と通常入口 | 対象ツリーの根拠と残件 |
| --- | --- | --- |
| ① 白紙から制作／戦場と素材・戦闘／技・人材／部隊・制作共通 | 白紙の作品に地図・兵種・人材（能力、所属、個人技）・技を作り、配置して保存→再読込→試験戦闘で初戦。通常タイトルからの出撃とは別に扱う。別枠で7地域の作品を通常出撃させる。 | ファイル確認：`editor_blank_project_campaign.gd`、`editor_first_battle_author.gd`、`check_unit_roster_editor.gd`、`editor_skill_cases_author_runtime.gd`。白紙からの作者操作と7地域・技全経路は未確認（#1120 #655 #648 #844 #845 #846 #1112 #1114）。 |
| ② イベント・演出を通常再生／戦略・戦闘イベント、演出・ボーン・音、描画・VFX | 分岐・選択肢、台詞・音・合成演出を配置し、前後にシークして保存→再読込。会話20行を通常プレイし、野戦・攻城でも共通演出を確認。 | ファイル確認：`check_battle_chapter_signals.gd`、`acceptance/editor_twenty_line_dialogue_author.gd`、`acceptance/editor_twenty_line_dialogue_play.gd`、`editor_cutscene_particle_blend.gd`。旧報告：`2026-12-06_issue-1110-twenty-line-dialogue.md` と同梱 `issue-1110/fog-ferry.zip`。最新の画面操作・逆再生・合成表現は未確認（#1115 #1119 #1117 #1134 #1141）。 |
| ③ 保存・旧作品・移設／制作共通・配布 | 作品とプレイデータを保存して閉じる→開き直す→別環境へ移す→登録→通常タイトル。旧版作品・旧セーブは別枠で開き、欠落参照があれば確認。 | ファイル確認：`check_portable_game.gd`、`check_portable_play_save_assets.gd`、`editor_cutscene_legacy_drafts.gd`。旧報告：`2026-12-04_issue-676-campaign-remote-transfer.md`。対象 SHA の全画面・旧作品・別ユーザー環境は未確認（#681 #680 #1130 #1140）。 |
| ④ 全勢力・全結末と途中再開／戦略と章・戦闘／技／効果・人材／部隊／AI | `data/strategy/returning_tide_campaign.json` を通常タイトルから遊び、勢力別に野戦・攻城・撤退・時間切れ・各結末を辿る。戦闘中に保存→再開し、防衛・援軍・退却を区別し、帰還・結果・章送りが二重反映されないことを確認。 | ファイル確認：`check_campaign_result_resume.gd`、`check_portable_campaign_endings.gd`、`check_battle_checkpoint.gd`。旧報告：`2026-12-04_issue-676-remote-all-campaign-results.md`。対象 SHA の全勢力・全結末と大軍途中再開は未確認（#1121 #1132 #1135 #1136 #646 #652）。 |
| ⑤ 作品検査と修復／制作共通・配布、戦場と素材 | 検証用作品で素材欠落・無効参照・進行不能を区別し、検査一覧→問題箇所→修正→再検査→通常プレイ。 | ファイル確認：`editor_project_check_dock.gd`、`editor_project_check_severity.gd`、`editor_scenario_asset_repair.gd`。実作者操作と進行不能を含む組み合わせは未確認（#670 #668 #1137 #1138）。 |
| ⑥ 大規模実測／描画・VFX・実測、戦場と素材、戦闘／技／効果 | 大地図の通常倍率、120対120等の初回表示・接敵後・途中再開、多層演出の連続ドラッグ・逆再生を分け、機材・規模・設定と計測結果を残す。 | ファイル確認：`editor_large_map.gd`、`editor_large_battle_surface.gd`、`bench_coalition_battle_render.gd`、`bench_battle_layered_seek.gd`。今回の実測値なし。個別の計測コードを統合性能合格に流用しない（#675 #521 #930 #652 #1118）。 |

## 2. 今回の実行結果

Windows / Godot 4.7.2、隔離したユーザープロファイルで画面なし実行。初回インポートは終了コード0（79.48秒）。`LuaDefaultObjectMetatable` の警告あり。限定2試験ではエラー表示なし。ログは `VahrenEX-Dot/godot-evidence`。

| 実行試験 | 結果 | 証拠の範囲 |
| --- | --- | --- |
| `check_portable_scenario.gd` | 成功27・失敗0、終了コード0 | 対象シナリオに限る。作品のまとめ・複製・出力・ランタイム読込を検査。作者の実画面や別物理ホストではない。 |
| `check_campaign_result_resume.gd` | 成功20・失敗0、終了コード0 | 戦果反映と再開の個別検査。通常タイトルから全勢力・全結末を通した証拠ではない。 |

合計はこの2試験の個別検査のみ（成功47・失敗0）。作者による実画面操作・別環境での通常プレイ・全件試験・照合値は今回未確認。

## 3. 次の受入・別件

まず空の検証作品で「作る→保存→閉じる→再読込→通常入口で遊ぶ」を記録し、移設・旧作品・全勢力経路・実測は上表の担当Issueで別々に確認する。各確認には対象SHA、作品、操作、実際の結果を残す。

別件の切り分け候補：別タブが記憶するゲーム用書き出し先に、現在のタブから書き出す操作の再現試験で拒否されなかった。#1124 の製品修正対象ではなく、担当Issueの重複を確認して切り分ける。

### 旧記録の読み分け

- #673 の別 Windows 環境・検証用 ZIP は当時の根拠（起点 `fac5653c`／`44130715`、[Actions 実行](https://github.com/ButaMonky/vahren-extension/actions/runs/47511294977) の実行 SHA `94844425`、送信・受信ホスト別）。最新候補で作者画面・描画・音を通した証拠とは扱わない。Linux 同梱バイナリの不一致 #475、素材の再配布条件 #680、全エディターの受入 #681 は別々に扱う。
- #930 の旧測定条件は120対120部隊（計1,920人）。最新の大軍一般、統合性能、多層・逆再生の結果ではない。
- #1070 と #1073 は終了済みで、後続の修正報告がある（`2026-12-05_issue-1070-windows-first-launch.md`、`2026-12-05_issue-1073-returning-tide-ending.md`）。旧「成功107・失敗1」は現在の未解決不具合ではなく、最新候補の判定には再試験が必要。

## 4. 12月9日夕方の限定受入（基準 52a4fd606）

| 軸 | 最新本線で確認済みの経路 | 未完・対象外 |
| --- | --- | --- |
| ② 旧新の台詞 | [#1108：73項目](https://github.com/ButaMonky/vahren-extension/issues/1108#issuecomment-7548401593)。旧単行・音声付き通常会話・旧字幕キー・並べ替えた台詞が混在する移設作品でF5。Godot完全終了後、同じ隔離プロフィールで通常タイトルから同じ話者と台詞のクリック待ちへ復帰し結末へ。保存SHA不変。 | 同一PCの描画あり、別PC・実音は含まない。参照した子の台詞の待ち #1141 は直接台詞とは別。 |
| ⑤ 戦闘Luaの修正と旧セーブ | [戦闘中F5：復帰拒否](https://github.com/ButaMonky/vahren-extension/issues/1138#issuecomment-7549044704)。隔離した同一登録作品の戦場Luaを1行変更。対して[戦闘前の戦略F5：27項目合格](https://github.com/ButaMonky/vahren-extension/issues/1138#issuecomment-7549117444)。通常タイトルから再出撃し、修正前から正常な合図と修正した合図が各1、元セーブSHA不変。 | 本体修正ではない。作者UIからの修正版再書き出し・別PC・別プロセス・その他の変更は未確認。戦闘中セーブを復帰可とは判定しない。 |
| ② 参照・直接の対照 | [#1141：既存5本73項目](https://github.com/ButaMonky/vahren-extension/issues/1141#issuecomment-7547647340)。直接クリック待ち、参照・移設、独立ループ、停止中の動き、戦闘台詞停止。全終了0。 | 子のクリック待ち・既読・履歴は未修正。F5は［直接の成功］と［参照の欠落］を合算しない。 |
| ③／④ 作品ZIPと再開 | [#681：橋作例17＋21項目](https://github.com/ButaMonky/vahren-extension/issues/681#issuecomment-7547499663)。4ファイルをZIP化・展開・元パスなし、別Godotプロセスで再登録と通常F5。チェックサム一致、援軍・合図は各1回、保存枠SHA不変。 | 同一PCの処理。実行ファイル付き配布版は未作成。過去の別WindowsホストCIは[別SHAの作品転送](https://github.com/ButaMonky/vahren-extension/issues/1140#issuecomment-7547572939)。 |
| ④ 勝敗と全画面演出 | [#1161：勝利時にも停止画](https://github.com/ButaMonky/vahren-extension/issues/1161#issuecomment-7546884327)。既知の敗戦・時間切れに加え通常勝利でも再現。Enterで戦略へ復帰。 | 23/0は現挙動を再現した診断であり、勝敗分岐の合格ではない。 |
| ⑤ 同名の窓画像 | [#668：17項目](https://github.com/ButaMonky/vahren-extension/issues/668#issuecomment-7547006638)。正しい場面の窓画像だけ差し替え、同名の別画像を保護。別フォルダーへ展開して画像を別名で保持、厳格再読込できた。 | 専用修復一覧での結果。通常検査で全欠落箇所へ案内する受入や実描画ではない。 |

上表は小さな独立試験の追記で、試作全体の完成・配布合格は未判定。本線製品には変更なし。
