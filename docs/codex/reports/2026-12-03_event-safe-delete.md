# 戦略イベントを参照確認付きで削除する

## 1. まとめ

イベント編集で「イベントを削除…」を使える。勢力の開始設定、共通の次章、結末別の次章、ほかの場面・入れ子の演出から使われている場合は、下の欄に参照元と解除方法を表示する。参照を外してから、名前付きの確認で削除できる。削除と同時に消えるイベント内の参照は、削除を妨げない。

## 2. 操作

1. 戦略地図のイベント編集を開き、イベントを選んで「イベントを削除…」を押す。
2. 画面下に参照元が出たら、案内された開始設定、次章、演出の参照を編集する。
3. もう一度押し、表示されたイベント名を確かめて「削除」を押す。変更は作品を保存したときに残る。

![外部の演出から参照されているイベントの削除を止めた画面](images/event-safe-delete.png)

## 3. 確認

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 1920×1080で削除ボタン、全参照の種類、キャンセル、確定直前の参照・選択変更、全削除から再追加、保存と再生 | 23 | 0 |
| 複製、帯の順番、戦略イベント編集と再生、作品検査、入れ子の演出 | 100 | 0 |

確定時はボタンを押したときのイベントIDで対象を探し直す。確認窓を開いてから参照が追加された場合も削除を止める。残したイベントを保存して開き直し、その場面を再生した。基点は `d22b560`、作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-event-safe-delete-dec03`、担当Issueは #236。

## 4. 変更範囲の検査

```
OK  docs/codex/reports/2026-12-03_event-safe-delete.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/event-safe-delete.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_composition.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_composition.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/tests/editor_event_safe_delete.gd（許可：prototypes/09_strategy/tests/editor_event_safe_delete.gd）
結果：OK 5 件、NG 0 件
```
