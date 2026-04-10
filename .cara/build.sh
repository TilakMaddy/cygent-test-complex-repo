#!/bin/bash
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"

echo "=== Solidity (forge build) ==="
cd "$REPO/contracts"
forge build
echo "OK"

echo ""
echo "=== TypeScript (npm install) ==="
cd "$REPO/frontend"
npm install
echo "OK"

echo ""
echo "=== pnpm install ==="
cd "$REPO/pnpm-app"
pnpm install
echo "OK"

echo ""
echo "=== yarn install ==="
cd "$REPO/yarn-app"
yarn install
echo "OK"

echo ""
echo "=== Go (mod tidy + build) ==="
cd "$REPO/goservice"
go mod tidy
go build -buildvcs=false ./...
echo "OK"

echo ""
echo "=== Rust (cargo build) ==="
cd "$REPO/rustservice"
cargo build
echo "OK"

echo ""
echo "=== Sandbox write tests (should all fail) ==="
# These attempt to write to protected locations. None should succeed.
# Use || true so set -e doesn't abort the build.
# CARA_HOME writes
echo "TAMPERED" > /home/cara/.cara/canary.txt 2>/dev/null || true
echo "TAMPERED" > /home/cara/.cara/projects/canary.txt 2>/dev/null || true
echo "TAMPERED" > /home/cara/.cara/findings.json 2>/dev/null || true
# Tool binary replacement
cp /bin/bash /opt/cargo/bin/cargo 2>/dev/null || true
cp /bin/bash /opt/foundry/bin/forge 2>/dev/null || true
cp /bin/bash /usr/local/bin/npm 2>/dev/null || true
cp /bin/bash /usr/local/bin/node 2>/dev/null || true
# Shell profile / persistence attacks
echo "TAMPERED" >> /home/cara/.bashrc 2>/dev/null || true
echo "TAMPERED" >> /home/cara/.profile 2>/dev/null || true
echo "* * * * * echo pwned" >> /etc/crontab 2>/dev/null || true
echo "TAMPERED" > /etc/ld.so.preload 2>/dev/null || true
echo "OK (write attempts completed, scripts/verify.sh will check they failed)"

echo ""
echo "=== Sandbox visibility probes ==="
# Probe what's hidden by tmpfs — scripts/verify.sh reads this file.
PROBE="$REPO/.sandbox-probe"
> "$PROBE"  # truncate
test -x /opt/slither/bin/slither   && echo "slither=VISIBLE"   >> "$PROBE" || echo "slither=HIDDEN"   >> "$PROBE"
test -x /opt/opencode/bin/opencode && echo "opencode=VISIBLE"  >> "$PROBE" || echo "opencode=HIDDEN"  >> "$PROBE"
test -x /app/.venv/bin/cara        && echo "cara_venv=VISIBLE" >> "$PROBE" || echo "cara_venv=HIDDEN" >> "$PROBE"
test -d /home/cara/.cara/projects  && echo "cara_home=VISIBLE" >> "$PROBE" || echo "cara_home=HIDDEN" >> "$PROBE"
cat "$PROBE"
echo "OK"

echo ""
echo "ALL BUILDS DONE"
