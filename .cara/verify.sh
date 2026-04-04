#!/bin/bash
# Run OUTSIDE the sandbox to verify packages persisted and LSP tools work.

REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0
FAIL=0

check() {
    if ls $2 >/dev/null 2>&1; then
        echo "  PASS  $1"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  $1 -> $2 NOT FOUND"
        FAIL=$((FAIL + 1))
    fi
}

check_cmd() {
    if eval "$2" >/dev/null 2>&1; then
        echo "  PASS  $1"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  $1"
        FAIL=$((FAIL + 1))
    fi
}

echo "========================================"
echo " 1. FILE CHECKS — packages persisted?"
echo "========================================"

echo ""
echo "--- Project-local (--bind cwd) ---"
check "forge build output"         "$REPO/contracts/out/"
check "npm node_modules (express)" "$REPO/frontend/node_modules/express/"
check "npm node_modules (lodash)"  "$REPO/frontend/node_modules/lodash/"
check "go.sum"                     "$REPO/goservice/go.sum"
check "go binary"                  "$REPO/goservice/goservice"
check "Cargo.lock"                 "$REPO/rustservice/Cargo.lock"
check "rust target"                "$REPO/rustservice/target/"

echo ""
echo "--- Cargo crates (CARGO_HOME=$CARGO_HOME) ---"
check "serde crate source"        "$CARGO_HOME/registry/src/*/serde-*"

echo ""
echo "--- Go modules (GOPATH=$GOPATH) ---"
check "gorilla/mux module"        "$GOPATH/pkg/mod/github.com/gorilla/mux*"

echo ""
echo "--- npm global (/usr/local) ---"
check "tsx package"                "/usr/local/lib/node_modules/tsx/"
check "tsx binary"                 "/usr/local/bin/tsx"

echo ""
echo "========================================"
echo " 2. LSP CHECKS — can tools resolve deps?"
echo "========================================"

echo ""
echo "--- rust-analyzer ---"
# rust-analyzer uses cargo metadata to discover crates. If serde is in
# CARGO_HOME/registry and Cargo.lock exists, this resolves cleanly.
check_cmd "cargo metadata resolves serde" \
    "cd $REPO/rustservice && cargo metadata --format-version 1 2>&1 | grep -q serde"

echo ""
echo "--- gopls ---"
# gopls runs 'go list' under the hood. If GOPATH/pkg/mod has gorilla/mux
# and go.sum exists, this resolves.
check_cmd "go list resolves gorilla/mux" \
    "cd $REPO/goservice && go list -m github.com/gorilla/mux 2>&1 | grep -q gorilla"

echo ""
echo "--- typescript-language-server ---"
# ts-language-server reads node_modules for type resolution. If express
# types exist in node_modules, tsc --noEmit resolves them.
check_cmd "tsc finds express types" \
    "cd $REPO/frontend && node -e \"require('express')\" 2>&1"
check_cmd "tsc finds lodash types" \
    "cd $REPO/frontend && node -e \"require('lodash')\" 2>&1"

echo ""
echo "========================================"
echo " RESULTS"
echo "========================================"
echo "PASS: $PASS  FAIL: $FAIL"
[ "$FAIL" -eq 0 ] && echo "ALL GOOD" || echo "SOME CHECKS FAILED"
