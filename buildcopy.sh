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
echo "=== Go (mod tidy + build) ==="
cd "$REPO/goservice"
go mod tidy
go build ./...
echo "OK"

echo ""
echo "=== Rust (cargo build) ==="
cd "$REPO/rustservice"
cargo build
echo "OK"

echo ""
echo "=== npm global (tsx) ==="
npm install -g tsx
echo "OK"

echo ""
echo "ALL BUILDS DONE"
