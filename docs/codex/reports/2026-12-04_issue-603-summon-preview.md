# 召喚の下見で射程と出現人数を確かめる

## 1. まとめ

Issue #603。召喚の下見で、敵を狙って詠唱を始める基本射程と、術者のそばに兵が出る模式図を並べた。一度に呼ぶ最大数と術者ごとの生存上限を表示する。空き足場と残っている生存枠で実際の出現人数が減ることも下見で読める。設定を変えると表示がすぐ更新される。

| 項目 | 結果 |
| --- | --- |
| 基本射程と出現位置 | 射程は固定の目盛りで、出現位置は術者と兵の模式図で表示 |
| 設定数と上限 | 入力に合わせて表示を更新し、保存・再読込・通常戦闘で設定を確認 |
| 実戦の扱い | 実戦の空き足場で位置が決まり、足場と生存枠に応じて召喚数が減る |
| 表示した距離 | 設定上の基本射程を表示。戦場での高低差や射程補正は下見に含めない |

![基本射程 8.5 マス、一度に 2 体、生存上限 3 体の召喚の下見](images/2026-12-04_issue-603-summon-preview.png)

## 2. 確認

Godot 4.7.2、Windows。画面写真付きの召喚試験と技の制作画面は画面ありで実行した。

| 試験 | 成功 | 失敗 |
| --- | --: | --: |
| 召喚の制作・画面写真・保存・再読込・通常戦闘 | 25 | 0 |
| 召喚の戦闘計算 | 11 | 0 |
| 槍突き | 10 | 0 |
| 追尾弾 | 15 | 0 |
| 範囲技 | 18 | 0 |
| 範囲技の連続発動 | 12 | 0 |
| 兵種の制作と配属 | 18 | 0 |
| 技の制作画面 | 14 | 0 |

先に追加した試験は、旧画面で下見に説明がないことを検出した。画面写真の初回確認で折り返しの説明が縦に広がり、窓が画面外にはみ出た。説明の初期幅に中央列の幅を使い、画面内に収まることを実画面試験で確認した。先の試行で技の制作画面の初期幅の試験も失敗した。作業後は各試験で別のユーザーデータ保存先を使って合格した。編集スクリプトの構文検査も終了コード 0。

## 3. 手で確かめる

1. 戦略地図で「技を作る…」を開き、「技を追加」から「召喚を追加」を選ぶ。
2. 射程、一度に呼ぶ数、生存上限を変え、橙色の線、出現の模式図、人数の説明を見比べる。
3. 再生位置を溜めから召喚まで動かす。選んだ人材に割り当てて作品を保存し、開き直す。
4. 試遊の通常戦闘でその人材を出撃させる。

## 4. 変更したファイル

- prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd。召喚の下見に目盛りと表示を追加。
- prototypes/09_strategy/tests/check_summon_skill_editor.gd。設定の変更に合わせた表示と実画面での収まりを確認。
- docs/codex/reports/images/2026-12-04_issue-603-summon-preview.png。通常の制作画面を撮影。

作業場所は C:/Users/Saito/.codex/worktrees/vahren-summon-preview-603/vahren-authoring-roundtrip-dec03。起点は bdf543420f3796d472026a2009cdd471312e8db0。実装は 408fb83。

## 5. 範囲検査

```text
OK  docs/codex/reports/2026-12-04_issue-603-summon-preview.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-603-summon-preview.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_summon_skill_editor.gd（許可：prototypes/09_strategy/tests/check_summon_skill_editor.gd）
結果：OK 4 件、NG 0 件
```
