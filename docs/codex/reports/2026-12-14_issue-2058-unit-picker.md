# #2058 テスト戦闘の編成画面と、ユニットの情報パネル

## したこと
- **情報パネル**（`scripts/unit_profile.gd` が文を作り、`scripts/unit_profile_panel.gd` が窓に並べる）
  - 段は「名前・種族・性別・クラス・Lv・移動型」「能力」「技」「耐性」。段を足すときは `SECTIONS` と `_section_〇〇` を足す。
  - 能力は HP・MP・攻撃・防御・魔力・魔抵抗・素早さ・技術・HP回復・MP回復・移動力。兵種の欄 `profile.stats` があればその数（作品の元の数）、無ければ兵種の欄の数。戦闘中は HP・MP を「今 / 最大」で出す。
  - 技は `profile.skills` を全部。`profile.leader_skills`・`profile.assist_skills` は別の行に出す。
  - 耐性は兵種の consti を 11 段階（致死〜無敵、`data/rules.json` の `unit_resist_levels`）の名前で出す。普通（`unit_resist_normal`、既定 5）は出さない。同じ段階は1行にまとめ、属性の一覧の `order` の順に並べる。名前は属性の一覧の `name`（前後の全角の空白は外す）。
- **編成画面**（`scenes/test_battle_picker.tscn`）
  - 上で戦場のファイル（data/stage_*.json）を選ぶ。左の一覧で兵種を選ぶと、中の情報パネルに出る。
  - 味方・敵それぞれ「隊長で部隊を足す」「部下を足す（上の人数）」「外す」。数の上限も、隊長と部下の組み合わせの決まりも無い。
  - 隊長の技などは、戦場のファイルの同じ隊長の部隊から写す（`scripts/test_battle_squads.gd` の `leader_templates`）。
  - 「戦闘開始」で `Bridge.test_battle` に渡して戦闘を開く。戦闘中の [Backspace] で編成に戻る。最後の編成は user://test_battle_picker.json に覚える。
- **戦闘画面**：一時停止中にユニットをクリックすると情報パネルを開く（敵も見られる）。動き出すと閉じる。

## 確かめたこと
- tests/check_issue_2058_unit_picker.gd：19 件通過（文の中身・段階のまとめ方・並び順・rules での変更・部隊の作り方・上限なし・実際に戦闘を組めること）。
- check_battle_unit_info 5 件通過。check_determinism の値は前と同じ（cb28a9fe94cc8b20）。
- 実際に画面を開いて、編成画面の情報パネルと、戦闘中の情報パネルを目で確かめた。

## 残り
- 戦闘中の能力は、技で上下した分（攻撃・防御など）をまだ出していない（HP・MP だけ今の値）。
