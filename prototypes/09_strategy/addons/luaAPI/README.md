Godot LuaAPI [v2.1-beta11](https://github.com/WeaselGames/godot_luaAPI/releases/tag/v2.1-beta11), standard Lua build (Lua 5.4.5). License: `LICENSE` (MIT, from the original `gdextension.zip`).

The libraries in `bin/` are rebuilt from that source with one small addition to Lua (`tools/native/luaapi/lua-jitnumbers.diff`):
`debug.setjitnumbers(on)` lets one Lua state write integral floats the LuaJIT way (`3.0` → `"3"`, also in `..` and `table.concat`).
The default is off, so every Lua state behaves exactly as upstream unless it turns this on. Only the cutscene "スクリプト制御" VM
(`scripts/strategy/cutscene_script_control.gd`) turns it on, so that AviUtl2 scripts written for LuaJIT print numbers the same way.

Rebuild both libraries with `bash tools/native/build_luaapi.sh <work folder>` (Linux or WSL; needs scons and mingw-w64).
`bin/SHA256SUMS` lists the hashes of the libraries built that way.

The original upstream archive had SHA-256 `d27808165e0573c85450862948cf502a4ae6b21ba1b33271ab67ad49c04ef157`.
