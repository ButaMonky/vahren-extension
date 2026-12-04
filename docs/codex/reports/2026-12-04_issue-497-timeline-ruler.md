# #497 タイムラインの時間を読みやすくする

## 1. まとめ

ボーンの動きの後半で18.5秒を探すと、変更前は16.00、16.67、17.33と表示され、区間や再生線の時刻を見比べにくかった。秒の目盛りをゼロから数えるようにし、同じ表示範囲で16秒、16.5秒、17秒のように読めるようにした。

| 画面 | 確認したこと |
| --- | --- |
| ボーン | 横に送っても目盛りの時刻がずれない。近くまで拡大したときは、1秒30コマの時計でコマ番号を表示する。 |
| 演出 | 短い演出を拡大したときも秒の目盛りが現れる。帯をShift付きで動かすと、画面の目盛りに合わせられる。 |
| ギミック | 帯・項目・イベントの表示で同じ目盛りを使う。拡大すると戦闘の設定にある1秒の刻み数を使ってコマを数える。 |

小さな目盛りを残しながら、数字が詰まるときは一部だけに番号を付ける設計を参照した。演出は秒で保存しているため、細かな範囲も秒で読めるようにした。 [Moho公式マニュアルのタイムライン](https://www.lostmarble.com/moho/manual/timelinewnd.html) [Adobe公式の時間表示](https://helpx.adobe.com/after-effects/desktop/animate-in-after-effects/add-timecode-and-time-display-units/timecode-time-display-units.html)

変更前（同じ16〜24秒の表示範囲）

![ボーンの上側の目盛りが16.67秒・17.33秒と表示されている](images/2026-12-04_timeline-ruler-before.png)

変更後

![同じ画面の目盛りが16秒・16.5秒・17秒と表示されている](images/2026-12-04_timeline-ruler-after.png)

## 2. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 共通目盛り。横送り、ズーム、24・30・60コマの時計、短い演出 | 18 | 0 |
| 演出の時間表示の既存試験 | 11 | 0 |
| ボーンの既存試験（Windows 1920×1080） | 39 | 0 |
| 演出のマウス操作とShift吸着（Windows 1920×1080） | 19 | 0 |
| ギミックの帯・キー・コマ表（Windows 1920×1080） | 13 | 0 |

専用試験は共通の部品を作る前に成功0、失敗1。短い演出を最大まで拡大した場合も初版では失敗し、細かい秒の選び方を調整した。ボーンの実画面は変更前後で同じ編集操作を行い、長い動きの後半でキー、選択、区間、再生線がそろうことを確かめた。C++、DLL、地図の読み書きは対象外。

## 3. 手で試す

1. ボーンの長い動きを開き、Ctrl＋ホイールで後半を拡大する。
2. 横にタイムラインを送り、画面が重なる区間の目盛りが同じ時刻に残ることを確かめる。
3. 短い範囲まで拡大し、細かな目盛りに切り替わることを確かめる。
4. 演出でShiftを押しながら帯の端を引き、表示されている時刻に吸着させる。

作業枝 codex/timeline-ruler-497、開始 2be7d3230e16ede49a92c7bb40f3d94c19064065。

## 4. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-497-timeline-ruler.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_timeline-ruler-after.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_timeline-ruler-before.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/motion_rig_timeline.gd（許可：prototypes/09_strategy/scripts/editor/motion_rig_timeline.gd）
OK  prototypes/09_strategy/scripts/editor/timeline_ruler.gd（許可：prototypes/09_strategy/scripts/editor/timeline_ruler.gd）
OK  prototypes/09_strategy/scripts/editor/timeline_view.gd（許可：prototypes/09_strategy/scripts/editor/timeline_view.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/tests/check_timeline_ruler.gd（許可：prototypes/09_strategy/tests/check_timeline_ruler.gd）
結果：OK 8 件、NG 0 件
~~~
