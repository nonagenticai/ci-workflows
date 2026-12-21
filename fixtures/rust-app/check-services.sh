#!/usr/bin/env bash
# Selftest probe for rust-preflight.yml's opt-in diff-scoped test mode.
#
# Runs as `test_command` from fixtures/rust-app. It proves three things the workflow owns:
#   1. test_command runs in working_directory (Cargo.toml is here) and the fixture tests pass;
#   2. Postgres 19 is up and reachable through TEST_DATABASE_URL/DATABASE_URL;
#   3. Redis is up and reachable through REDIS_URL.
set -euo pipefail

test -f Cargo.toml
cargo test --locked

python3 - <<'PY'
import os
import socket
import subprocess

for key, port in (
    ("DATABASE_URL", 5432),
    ("TEST_DATABASE_URL", 5432),
    ("REDIS_URL", 6379),
):
    url = os.environ.get(key, "")
    assert url, f"{key} is empty"
    with socket.create_connection(("127.0.0.1", port), timeout=5):
        pass
    print(f"{key} reachable on 127.0.0.1:{port}: {url}")

version = subprocess.check_output(
    ["docker", "exec", "preflight-pg", "psql", "-U", "postgres", "-tAc", "show server_version_num"],
    text=True,
).strip()
assert version.startswith("19"), f"expected Postgres 19, got server_version_num={version}"
print(f"Postgres server_version_num={version}")
PY
