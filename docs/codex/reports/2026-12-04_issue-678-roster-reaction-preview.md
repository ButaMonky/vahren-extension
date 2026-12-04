# #678 兵種の下見で動きの未設定と一度だけの再生を確認

「兵種と配属」の「動き」で待機、歩き、槍突き、被弾、倒れるを確認する。動きファイルを読めた兵種は、用意していない動きにも「未設定」を付けて一覧に出し、選ぶと戦闘での扱いを説明する。部品画像の欠落は引き続き向きごとに表示し、説明にマウスを置くとパスが出る。

被弾と倒れる動きは下見でも一度ずつ再生する。被弾後の下見は待機に戻り、倒れる動きの後は表示が消える。「最初から」で繰り返し確認できる。

![奥向きの倒れる動きと再生ボタン](images/roster-reaction-preview.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 兵種の下見・Windows Radeon OpenGL 1920×1080 | 21 | 0 |
| 兵種の制作と配属 | 18 | 0 |
| 配属した部隊の比較 | 11 | 0 |

未設定の被弾と倒れる動き、欠落した向き、回復後の姿勢、消えた後の再生し直しを確認した。追加した試験用ファイルの初回は Godot の名前型を動きIDに使ってしまい、実際の保存形式と同じ文字列のIDに直した。戦闘の処理や地図の読み書きには差分がない。戦闘の被弾は #734、倒れる動きは #737 で確認済み。倒れる動きの Linux 用 DLL 相当の組み直しはプロジェクトの手順に従って未実施。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-678-roster-reaction-preview.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/roster-reaction-preview.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd（許可：prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/editor_unit_roster_workspace.gd（許可：prototypes/09_strategy/tests/editor_unit_roster_workspace.gd）
結果：OK 4 件、NG 0 件
```
