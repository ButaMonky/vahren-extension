# 報告：Issue #846 人材の窓は「適用」を押さないと変更が入らず、押し忘れやすい

- 担当：Claude
- ブランチ：claude/person-live-apply（prototypes-02-09 の上）
- 作者の決定（2026-12-05 22:48）：ほかの窓と同じく打ったその場で反映し、Ctrl+Z で戻せるようにする。

## したこと（scenario_person_editor.gd）
- **作った人材**は、名前・数値・勢力・拠点・戦略技能を変えたその場で作品に入る。戦略地図も「変更あり」になる。「適用」ボタンは出さない。別の人材へ移る・閉じる時の確認も出ない。
  - 空の名前は作品に入れず、入力欄の下で知らせる。
  - 勢力を変えた時、今の拠点がその勢力の物でなければ、その勢力の最初の拠点へ移す（拠点が空のまま作品に入らないように）。拠点の無い勢力は選べず、理由を出す。
- **窓の中の履歴**：「元に戻す」「やり直す」ボタンと Ctrl+Z／Ctrl+Y（Ctrl+Shift+Z もやり直し）。
  - 続けて打った文字や数字は 1 回の変更にまとめる（欄から離れると区切る）。
  - 勢力と拠点の変更は 1 回で戻る。人材の追加も元に戻す・やり直すができる。
  - 文字を打っている欄の中では、その欄の取り消しを使う（打ち直した文字はすぐ作品に入る）。
  - 戻すと、その人材を選び直して表示する。
- **新しい人材と複製**は、これまでどおり ID と名前を決めて「追加」を押すまで下書き。下書きのまま切り替える・閉じる時は「追加して進む／編集を続ける／捨てる」の確認を出す（未適用の印もこれまでどおり）。下書きの間は元に戻すを使わない。

## 試験
- `tests/editor_person_pending_draft.gd` を新しい動きに書き直した（24/24）。
  - その場で入る・続けて打った名前が 1 回で戻る・数値と Ctrl+Z／Ctrl+Y・勢力を変えると拠点も移る・空の名前・下書きの確認・追加の取り消しとやり直し・複製を捨てて閉じる。
- 「適用」を押していた既存の試験を、その場で入る形に合わせた。
  - `editor_person_combat_skill_handoff`：確認なしで技の画面へ移り、元に戻すで兵数だけ戻る。14/14。
  - `editor_chapter_person_rewards` 23/23、`editor_chapter_person_level` 18/18、`editor_project_check_dock` 23/23。
- そのまま成功（すべて成功）
  - `editor_strategy_person_duplicate` 23、`editor_blank_project_campaign` 62、`check_authored_scenario_roundtrip` 54。
  - `check_strategy_project_inspector` 32、`editor_person_start_authoring` 47、`editor_returning_tide_author_roster` 249、`editor_scenario_person_search` 11。
- `check_strategy_person_editor.gd` は、この変更の前（起点の本線）から 9 件失敗している（「新規」ボタンで始める所から失敗）。この PR では直していない。
