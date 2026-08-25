#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

lua_runtime="${LUA_RUNTIME:-luajit}"

if ! command -v "$lua_runtime" >/dev/null 2>&1; then
    printf 'Lua runtime not found: %s\n' "$lua_runtime" >&2
    exit 1
fi

"$lua_runtime" tests/test_planner.lua
"$lua_runtime" tests/test_recovery.lua
"$lua_runtime" tests/test_engine.lua
"$lua_runtime" tests/test_reconciler.lua
"$lua_runtime" tests/test_profiles.lua
"$lua_runtime" tests/test_profile_codec.lua
"$lua_runtime" tests/test_llm_prompt.lua
"$lua_runtime" tests/test_character_export.lua
"$lua_runtime" tests/test_wow_api.lua
"$lua_runtime" tests/test_ui.lua
"$lua_runtime" tests/test_minimap.lua
"$lua_runtime" tests/test_startup.lua
./tests/test_install_guard.sh
