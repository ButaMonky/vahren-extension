# #565 技の命中Luaで関数と作品の効果IDを調べる

## 1. まとめ

技の命中Luaに「関数と効果ID」を追加しました。使える三つの関数を確認し、作品で追加した効果を名前とIDで選べます。呼び出しはクリップボードにコピーするか、Lua本文のカーソル位置に挿入できます。

![命中Luaの下に、関数と作品の効果「冬の薄霧」を表示](images/2026-12-04_skill-hit-lua-help.png)

## 2. 仕様と確認結果

| 項目 | 結果 |
|---|---|
| 関数の案内を開閉 | 初めは閉じ、開くと `hit_damage()`、`battle_tick()`、`apply_status(effect_id)` の形と意味を表示。 |
| 作品の効果を選ぶ | 命中時に使える時間付きの効果を、表示名とIDで表示。作品で追加した「冬の薄霧」が候補に入り、持続時間0の「谷の霧」は候補から外れる。 |
| 呼び出しをコピー・挿入 | 実画面でコピーして呼び出しが一致。挿入は本文の前後を残し、入力欄に戻る。 |
| 試す・保存・再読込 | 試した結果に効果IDが出る。保存後に作品を開き直して、周囲の条件とコメントを含むLua本文が一致。 |

## 3. 試験

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 命中Luaの関数と効果ID、1920×1080 Windows OpenGL | 14 | 0 |
| 同じ専用試験、画面なし | 11 | 0 |
| 範囲技の命中Luaの制作画面、画面なし | 8 | 0 |
| 追尾弾の命中Luaを制作し通常出撃、画面なし | 30 | 0 |
| 槍突きの命中Luaを制作し通常出撃、画面なし | 24 | 0 |

実装前の専用試験は案内がないため、成功3・失敗1でした。最初の画面試験で、案内の折り返しによって窓が下へ伸びる問題を見つけ、固定の三行で表示するように修正しました。槍の既存試験では一度出撃に失敗しましたが、別の試験用プロフィールで再実行し、変更前・変更後とも24件成功を確認しました。

## 4. 手で確かめる方法

1. 作品の「効果を作る」で、続く秒が0より大きい効果を作ります。
2. 「技を作る」で、範囲技などを作り「命中時のLua」を開きます。
3. 「関数と効果ID」で効果を選び、呼び出しをコピーするか、本文に挿入します。
4. 「試す」で効果IDを確かめ、「保存」します。作品を開き直して本文を確認します。

## 5. 変更したファイル

- `scripts/strategy/combat_skill_editor.gd` に折りたためる案内、効果の選択、コピーと挿入を追加。既存の試す処理と作品の効果一覧を使う。
- `tests/editor_skill_hit_lua_help.gd` に専用試験を追加。

作業先は `%LOCALAPPDATA%/Temp/vahren-skill-lua-help-dec04`。起点は `a125d79ced4b7123440966180e44d68b9c893f0e`。

## 6. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-565-skill-hit-lua-help.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_skill-hit-lua-help.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/editor_skill_hit_lua_help.gd（許可：prototypes/09_strategy/tests/editor_skill_hit_lua_help.gd）
結果：OK 4 件、NG 0 件
~~~
