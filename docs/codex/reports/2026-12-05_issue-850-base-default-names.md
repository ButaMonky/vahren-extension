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
