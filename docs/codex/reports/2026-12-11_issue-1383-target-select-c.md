# Issue #1383 成長⑤c：スキルエディターに補助の技の欄

- ブランチ：claude/project-thread-3c1jb4（⑤b の上）
- 仕様：docs/codex/tasks/BATTLE-TARGET-SELECT.md（§5・§8 ⑤c）
- 担当：architect（実装）、reviewer（独立レビュー：承認）、親（指摘の修正・報告・PR）

## したこと
- 「技を追加 ▾」に「補助を追加」。右の欄に、対象（範囲内の味方全員／範囲内の味方1人（まだかかっていない人を近い順）／人材を名指し／範囲に関係なく味方全員）、範囲（マス）、人材、かける状態、重ね数、待ち時間、自分にもかける。
- 手で書いた4種以外の target は「詳細（データで設定）」と出し、対象を選び直すまで書き換えない。
- 下見：範囲は円、全体は「全体」の文字、名指しは人材名。
- 「かけたときの Lua」ボタンは、命中時の Lua の画面を題名と案内文を変えて使う。
- 新しいファイル combat_skill_target_panel.gd に欄をまとめ、combat_skill_editor.gd は小さな変更だけ。イベントエディターと strategy_map_editor.gd には触れていない。

## 決めた所
- 重ね数が 1 のときは `stacks` を書かない。「自分にもかける」を外したときだけ `include_self: false`。
- 作品に人材がいないときは「人材を名指し」を選べない。状態も Lua も無いときは短い案内を出す。

## レビューの指摘
- target が辞書でない値のとき「自分にもかける」で落ちうる → 直した。
- 「かけたときの Lua」画面の関数一覧の説明が命中時（敵向け）のまま → ⑤d で直す。

## 試験（すべて本物のマウス・キー入力 root.push_input）
- 新規 editor_ally_buff_skill 35/0
- editor_skill_exp_steal、editor_skill_hit_lua、check_skill_editor_f8、check_heal_skill_editor、editor_skill_cast_lua、editor_skill_hit_lua_help、editor_skill_impact_followup、editor_skill_cases_author_runtime：失敗0
- editor_skill_workspace：変更前と同じ 1件失敗（既知）

## 残り
- ⑤d Lua（select_units・unit_・status_、かけたときの Lua の説明文）
