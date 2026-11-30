#!/usr/bin/env bash
# Format check, lint and type check. Run before every commit: ./check.sh
set -uo pipefail
cd "$(dirname "$0")"
TOOLS="${TOOLS:-}"
fail=0
rojo sourcemap default.project.json -o sourcemap.json >/dev/null || fail=1
stylua --check src || fail=1
if command -v selene >/dev/null; then selene src || fail=1; fi
luau-lsp analyze --sourcemap=sourcemap.json --definitions="${LUAU_TYPES:-globalTypes.d.luau}" src || fail=1
exit $fail
