"""Runs tests/test_*.lua in Lua 5.4, the version UE4SS uses. Needs: pip install lupa"""
import pathlib
import sys

from lupa import lua54

ROOT = pathlib.Path(__file__).resolve().parent.parent
failed = 0
for path in sorted((ROOT / "tests").glob("test_*.lua")):
    lua = lua54.LuaRuntime()
    lua.execute("package.path = ...", f"{(ROOT / 'CrabReplay' / 'Scripts').as_posix()}/?.lua")
    try:
        lua.execute(path.read_text(encoding="utf-8"))
        print("ok  ", path.name)
    except Exception as error:
        failed += 1
        print("FAIL", path.name, error)
sys.exit(1 if failed else 0)
