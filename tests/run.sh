#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
nvim --version
clangd --version
FOAM_TEST_OUT="$work/expanded.C" nvim --headless -u NONE -i NONE -n -l tests/check.lua
for test in headers inline shared standalone; do
    nvim --headless -u NONE -i NONE -n -l "tests/$test.lua"
done
for file in example/miniFoam.C "$work/expanded.C"; do
    "${CXX:-c++}" -std=c++17 -Iexample "$file" -o "$work/miniFoam"
    "$work/miniFoam"
done
nvim --headless -u NONE -i NONE -n -l tests/live.lua
