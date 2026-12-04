# 作業報告：「返し潮の灯台」の10章80場面を制作画面で組み込む

- 仕様：Issue #780（親 #758）。担当 Codex。
- 作業枝：`codex/returning-tide-author-events`。起点：`ff58da4`。
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

空の作品から地図・人材・技を作り直す試験に、10章・80場面を制作する経路を追加した。序章、会話、選択肢、条件、戦闘の勝利・敗北・撤退・時間切れから、各場面・次章に進む設定を画面で行った。作者画面で割り当てられたIDに合わせ、再開発・山道の開通・指揮交代・城と守備隊の公開を行うLuaの拠点・勢力参照をつないだ。

東西の浮上演出はそれぞれ5.6秒、背景2枚、効果1帯、字幕2帯、目印3個を作者画面で設定した。不透明度のキーの値・時刻・曲線と、別フォルダーへ移した後のPNGの中身も照合した。

![沖の合図の編集画面で浮上演出の2秒目を下見](images/2026-12-04_issue-780-returning-tide-author-events.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 制作・保存・再読込・作品移動、ヘッドレス | 543 | 0 |
| 同じ確認、Windows 1920×1080、演出の画面記録を含む | 544 | 0 |

- `tests/editor_returning_tide_author_events.gd` を追加。最初の確認では、目印名はEnterで確定する欄に対して文字の変更までしか送っていなかったため既定名のままになった。確定操作を加え、不透明度の数値は表示精度で照合した。
- 製品と戦闘、データ形式に変更がないため、照合値7本の個別実行は対象外。
- 書き出した作者制作物を両勢力の序章から、章・浮上演出・攻城戦を経て結末へ通す点検は #758 で続ける。

## 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-780-returning-tide-author-events.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-780-returning-tide-author-events.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_author_events.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_author_events.gd）
結果：OK 3 件、NG 0 件
```
