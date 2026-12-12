# 報告書：#1580 兵種・人材の編集画面の能力の欄（#1482 段階⑤）

- 担当：Claude Duet
- 仕様書：docs/codex/tasks/BATTLE-VT-COMBAT.md §1・§2・§7-5
- ブランチ：`claude-duet/1580-unit-vt-stats`（起点 prototypes-02-09 `85978fb`）

## できたこと
- 「兵種と配属」の画面に「原作の能力」の欄を足した：魔力量（mp）・魔力（magic）・魔守り（magdef）・技術（dext）・体力回復（hprec）・魔力回復（mprec）・勇猛（brave）・召喚の限度（summon_max、0 で欄を消す）。
- 属性への耐性の表（consti）：同梱の属性の一覧（data/attributes.json）の順に 0〜10 で直せる。書いていなければ 5 を出し、5 に戻した属性は表から外す。表示名で書いた耐性もその属性の行で読み書きする。一覧に無い名前は行を足して出す。
- 自作の能力（custom）：名前を入れて「足す」、値を直す、「消す」。名前を変えるときは消して足し直す。
- 新方式の作品（`"combat": "vt"`）だけ「行動の速さ」の欄を出し、`speed` に書く。書いていなければ攻撃の間隔と同じ間隔になる値（4000 ÷ (間隔 × 100)）を出す。
- 新方式の作品で「移動の速さ」を直したとき、動き方の文字が `move` にあれば原作と同じ `movetype` へ移してから数の `move` に書く（今までは行動の速さの `speed` に書いてしまっていた）。
- 開くだけでは何も書かない。内蔵の兵種は見るだけ。

## 決めたこと（変えられる）
- 人材ごとの能力は、今の作りでは人材が隊長の兵種を持つ形なので、兵種の欄として直す。人材の編集画面（scenario_person_editor.gd）は触っていない。
- 作品ごとの属性の一覧の読み込みはまだ無いので、耐性の表は同梱の一覧を使う。
- 範囲：mp 0〜99999、魔力・魔守り・技術・回復 0〜9999、勇猛 0〜100、召喚の限度 0〜999、行動の速さ 0〜9999、自作の能力 −999999〜999999。作品の検査（scenario_authoring.gd）は PR #1533 が触っているので変えていない。

## 変更ファイル
- `prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd`
- 新規 `prototypes/09_strategy/tests/editor_vt_unit_stats.gd`

## 試験（Linux、Godot 4.7.2、xvfb で窓あり）
- editor_vt_unit_stats 30/0（新規。保存・開き直しで同じ値、開いて閉じても作品の中身が同じ、新方式の欄）
- check_unit_roster_editor 24/0、editor_unit_roster_search 17/0、editor_unit_roster_workspace 20/0、editor_returning_tide_author_roster 249/0、editor_author_deform_battle 58/0、editor_blank_project_campaign 62/0、check_vt_stat_names 37/0、check_formation_unit_chips 24/0
