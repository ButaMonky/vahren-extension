# TASK-3210　ビルド対象の追加
#3210 の追加登録。実装で使うGodotのクラスがCIの限定生成対象にないため、使用するクラス名を登録する。検査内容・照合値の変更なし。既存の登録分と分けて検査する。
```scope
allow: tools/godot_cpp_build_profile.json
```
