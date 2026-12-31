"""Run stock Lua 5.4 via its shared library on Linux when the CLI is unavailable."""
import ctypes
import ctypes.util
from pathlib import Path
import os

os.chdir(Path(__file__).resolve().parents[2])
name = ctypes.util.find_library("lua5.4")
if not name:
    raise SystemExit("Install Lua 5.4 or run lua vicehook/tests/run.lua.")
lua = ctypes.CDLL(name)
lua.luaL_newstate.restype = ctypes.c_void_p
lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
lua.luaL_loadfilex.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p]
lua.lua_pcallk.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_longlong, ctypes.c_void_p]
lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.POINTER(ctypes.c_size_t)]
lua.lua_tolstring.restype = ctypes.c_char_p
lua.lua_close.argtypes = [ctypes.c_void_p]
state = lua.luaL_newstate()
lua.luaL_openlibs(state)
try:
    rc = lua.luaL_loadfilex(state, b"vicehook/tests/run.lua", None)
    if rc == 0:
        rc = lua.lua_pcallk(state, 0, 0, 0, 0, None)
    if rc:
        raise SystemExit(lua.lua_tolstring(state, -1, None).decode())
finally:
    lua.lua_close(state)
