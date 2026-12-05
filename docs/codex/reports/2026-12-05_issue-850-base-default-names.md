# #850 拠点の名前の初期値を重ならなくし、足した直後に名前の欄へ

- 担当：Claude ／ 起点：9c6defc（prototypes-02-09）／ ブランチ：claude/base-default-names

## 直したこと
- 戦略地図に拠点を足すと、名前の初期値が「新しい拠点」で全部同じだった → 「拠点1」「拠点2」…のうち、まだ使われていない一番小さい番号にした（strategy_map_editor.gd の next_base_name()）。
- 足した直後に、右の「名前」の欄が選ばれ、名前がまるごと選択された状態になる。そのまま打てば置き換わり、Enter で確定して欄から抜ける。道具は「拠点を足す」のままなので、続けて次を足せる。
- 既にある拠点を選んだだけのときは、名前の欄に移らない（地図の操作を邪魔しない）。

## 試験
- 新規 tests/strategy_base_default_names.gd：21/0（直す前は next_base_name が無く途中で止まる）。
- 既存 tests/check_strategy_new_project.gd：22/0。

## さわったファイル
- prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（拠点を足す処理・名前の欄・_line が欄を返すように）
- prototypes/09_strategy/tests/strategy_base_default_names.gd（新規）

## 本線へ取り込む前の再確認（2026-12-06）

本線 `e646c23fa1980fd0f249de9ac833617d1e4b76e8` に #874 の元のコミットを合わせ、フォーカスの問題を修正した。名前欄に遅延してフォーカスを当てると、同じフレームに別の拠点を選んだとき、もう表示していない古い欄へフォーカスを当てていた。拠点を足した時点で、その場で新しい名前欄を選んで全選択する。

| Windows 1920×1080、Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 拠点の初期名・連続操作・入力欄 | 22 | 0 |
| 新規作品と勢力 | 23 | 0 |
| 内蔵効果の一覧と複製 | 11 | 0 |

変更前に、同じフレームで切り替える専用試験が21件成功・1件失敗、`grab_focus` エラーあり。修正後にエラー、リークなし。背景選択の回帰試験は #1146 を含む本線で実行した。範囲 OK 3、NG 0。Windowsの試験に使用、native と地図の保存形式に差分なし。

```scope
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/strategy_base_default_names.gd
```
