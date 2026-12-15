#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
[ -x .venv/bin/python ] || python3 -m venv .venv
.venv/bin/python -c "import aiohttp" 2>/dev/null || .venv/bin/python -m pip install -r bridge/requirements.txt
exec .venv/bin/python -m bridge.server
