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

## 本線へ取り込む前の再確認（2026-12-06）

#1099 のコミットを保持して、背景選択の試験修正 #1146 を含む状態で検証した。既存人材の改名が作品には入る一方、一覧に旧名が残っていた。名前を保存したときは、同じ窓の検索結果と並び順も更新する。登録済みの名前に末尾の空白を加えただけでも「未適用」になる問題は、確認を新規・複製の下書きに限って解消した。新規と複製は引き続き「追加」まで下書き。

![登録済みの人材を即時編集し、窓内の履歴で戻せる](images/issue-846-person-live.png)

最初の統合では既存試験が従来の「適用」の期待で4件失敗した。試験を作者決定の即時反映・取り消しに合わせた後、同じ窓の一覧と末尾空白を試した時点では、専用試験24件成功・2件失敗。2件を修正し、新規追加の保護、技能と兵数の取り消し、保存、通常戦闘への引き継ぎを維持した。

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 人材制作と通常戦闘への引き継ぎ | 26 | 0 |
| 即時反映と下書き、技への移動 | 24／14 | 0 |
| レベル、戦功と報酬、作品の検査 | 18／23／23 | 0 |
| 複製、空の作品からの制作、作品の保存 | 23／62／54 | 0 |
| 作品の検査、人材で開始、独自作品の人材点検、人材検索 | 32／47／249／11 | 0 |
| 合計13本 | 606 | 0 |

最終本線 `b17470309666853c30ad5787bb2d9fd69e444664` を合わせ、Windows 1920×1080 で人材制作26件、即時反映と下書き24件、新規作品23件を再確認した。失敗0、エラーとリークなし。範囲 OK 9件、NG 0。native と地図の読み書きに変更なし。枝 `codex/person-live-apply-verified`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-1099-person-live-verified`。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_person_editor.gd
allow: prototypes/09_strategy/tests/check_strategy_person_editor.gd
allow: prototypes/09_strategy/tests/editor_chapter_person_level.gd
allow: prototypes/09_strategy/tests/editor_chapter_person_rewards.gd
allow: prototypes/09_strategy/tests/editor_person_combat_skill_handoff.gd
allow: prototypes/09_strategy/tests/editor_person_pending_draft.gd
allow: prototypes/09_strategy/tests/editor_project_check_dock.gd
```
