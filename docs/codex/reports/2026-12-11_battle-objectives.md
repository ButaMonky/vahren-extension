# 戦闘の勝ち条件（人材・目印の部隊を倒したら決着）

- 作者の決定（2026-12-11、カード）：勝ち条件は一覧で並べる／どれか1つで決着（全滅・時間切れは常に有効）／倒す相手は人材ID＋「目印」の名前で指定。結果は勝ち・負けの2つだけ。
- データ：拠点の `battle_objectives`＝`[{"kind":"defeat","person":"人材ID" または "mark":"目印","winner":"attack"|"defend"}]`（最大16件）。戦闘の設定には `objectives` として渡す。目印は戦場データの部隊の `mark`。
- 変更：`scripts/battle_objectives.gd`（検査・整形）、`battle_sim.gd`（毎刻み、決着前に条件を調べ、成立したら既存の `resolve_battle` で決着）、`strategy_battle.gd`（拠点→戦闘の設定）、`scenario_authoring.gd`（作品検査）、`strategy_map_editor.gd`（拠点の「戦闘の勝ち条件」欄）。C++ は変更なし（再ビルド不要）。
- 決まり：同じ刻みに全滅・時間切れが起きたら、そちらが先（条件の判定は計算の後）。出撃していない・撤退しただけの人材は成立しない。存在しない目印は何も起こさない。隊長が倒れても敗北にはしない（作者の方針どおり、倒れたら負けの条件を自分で置いたときだけ）。
- 試験：`tests/check_battle_objectives.gd` 成功 16。`check_battle_timeout`・`editor_returning_tide_geography`・`editor_returning_tide_authored_field_results` は変わらず成功。
- 未確認・残り：制作画面の見た目の確認（画面操作）は未実施。「物を壊す・取る」「区域を占領する」は次の段階。目印を部隊・物の設定画面から付ける入口は未実装（今は戦場データの `mark` に書く）。
