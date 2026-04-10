#!/bin/bash
# Wipe all build artifacts inside the repo (cwd).
# Does NOT touch external caches (cargo registry, go modules, pnpm store, etc.)

REPO="$(cd "$(dirname "$0")/.." && pwd)"

echo "Wiping build artifacts in $REPO..."

rm -rf "$REPO/contracts/out" "$REPO/contracts/cache"
rm -rf "$REPO/frontend/node_modules"
rm -rf "$REPO/frontend/dist"
rm -rf "$REPO/pnpm-app/node_modules"
rm -rf "$REPO/yarn-app/node_modules"
rm -rf "$REPO/goservice/goservice"
rm -rf "$REPO/rustservice/Cargo.lock" "$REPO/rustservice/target"
rm -f "$REPO/.sandbox-probe"

echo "Done"
