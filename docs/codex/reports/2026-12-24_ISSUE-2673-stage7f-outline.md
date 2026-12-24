# #2673 段階7：輪郭の座標（outline.get）

スクリプトから、今の物の絵の「ふち取りの線」の座標を取れるようにした。旧 AviUtl の有志プラグインを参考にした段の残りで、こちら独自の機能（コードは写していない）。

## 使い方
```lua
local loops, n = outline.get()          -- outline.get(しきい値, 粗さ) も可
for i = 1, n do
  for _, p in ipairs(loops[i]) do
    obj.load("figure", "円", 0xffff00, 6)
    obj.draw(p.x, p.y)                  -- p.x, p.y は絵の中心が 0,0
  end
end
```
- しきい値（0〜254、既定127）：これより不透明な所を「中身」とみなす。
- 粗さ（0.5〜100画素、既定1）：大きいほど点が減る。
- 離れた形は別々の線になる。内側の穴の線は出ない。
- 1回の文で4回まで。点は1回の呼び出しで合計4096個まで（入り切らない線は出ない）。
- 絵の大きさは 1920×1080 の画素数まで。超えると空になる。
- `outline` という名前の変数を「無ければ0」の形（`outline = outline or 0`）で使う台本は、表が入るので書き換えが要る。`obj.setanchor("outline", n)` も使えない。
- 文字や図形の物は、`obj.getpixel` と同じく最初のコマだけ空になることがある。

## 決めたこと（変えられます）
名前は `input.`・`sound.` と同じく独自の表 `outline` にした。AviUtl2 が後で `obj.` に同じ名前を作ってもぶつからない。

## 確かめたこと（Linux、Godot 4.7.2）
- cutscene_script_s7_outline：10件合格
- cutscene_script_s3_data：56件合格、cutscene_script_s3_pixels：80件合格
- 実際の演出エディターの画面での目視は未確認
