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

# Verify a symlink exists AND its target is resolvable
check_symlink() {
    if [ -L "$2" ] && [ -e "$2" ]; then
        echo "  PASS  $1 (symlink, target exists)"
        PASS=$((PASS + 1))
    elif [ -L "$2" ]; then
        echo "  FAIL  $1 -> $2 is a BROKEN symlink (target missing)"
        FAIL=$((FAIL + 1))
    else
        echo "  FAIL  $1 -> $2 NOT FOUND"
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
echo "--- pnpm node_modules ---"
# pnpm creates node_modules/.pnpm/ with real files and top-level symlinks.
# The symlinks must resolve — if they point to an ephemeral store, they break.
check      "pnpm .pnpm dir"               "$REPO/pnpm-app/node_modules/.pnpm/"
check      "pnpm axios in .pnpm"           "$REPO/pnpm-app/node_modules/.pnpm/axios@*/node_modules/axios/"
check      "pnpm zod in .pnpm"             "$REPO/pnpm-app/node_modules/.pnpm/zod@*/node_modules/zod/"
check_symlink "pnpm axios top-level symlink"  "$REPO/pnpm-app/node_modules/axios"
check_symlink "pnpm zod top-level symlink"    "$REPO/pnpm-app/node_modules/zod"

echo ""
echo "--- pnpm store (PNPM_STORE_DIR=$PNPM_STORE_DIR) ---"
# Store must live at the dedicated dir, NOT inside the repo or on tmpfs.
check "pnpm store exists"             "$PNPM_STORE_DIR/"
check "pnpm store has content"        "$PNPM_STORE_DIR/v*/"
check_cmd "pnpm store not in repo" \
    "! echo '$PNPM_STORE_DIR' | grep -q '$REPO'"
check_cmd "pnpm store not on tmpfs" \
    "! echo '$PNPM_STORE_DIR' | grep -q '^/tmp'"

echo ""
echo "--- npm cache (NPM_CACHE_DIR=$NPM_CACHE_DIR) ---"
check "npm cache exists"          "$NPM_CACHE_DIR/"
check "npm cache has content"     "$NPM_CACHE_DIR/_cacache/"

echo ""
echo "--- yarn node_modules ---"
check "yarn node_modules (chalk)"     "$REPO/yarn-app/node_modules/chalk/"
check "yarn node_modules (commander)" "$REPO/yarn-app/node_modules/commander/"

echo ""
echo "--- yarn cache (YARN_CACHE_DIR=$YARN_CACHE_DIR) ---"
check "yarn cache exists"         "$YARN_CACHE_DIR/"
check_cmd "yarn cache has content" \
    "ls $YARN_CACHE_DIR/v*/ >/dev/null 2>&1 || ls $YARN_CACHE_DIR/*.tgz >/dev/null 2>&1 || [ \$(ls $YARN_CACHE_DIR/ 2>/dev/null | wc -l) -gt 0 ]"

echo ""
echo "--- Cargo crates (CARGO_HOME=$CARGO_HOME) ---"
check "serde crate source"        "$CARGO_HOME/registry/src/*/serde-*"

echo ""
echo "--- Go modules (GOPATH=$GOPATH) ---"
check "gorilla/mux module"        "$GOPATH/pkg/mod/github.com/gorilla/mux*"

echo ""
echo "========================================"
echo " 2. CACHE REUSE — reinstall uses cache?"
echo "========================================"
echo ""
echo "Wiping node_modules/target and reinstalling to verify caches are reused..."

# npm: wipe and reinstall — should not re-download
rm -rf "$REPO/frontend/node_modules"
NPM_OUT=$(cd "$REPO/frontend" && npm install 2>&1)
check_cmd "npm cache reused (no network fetch)" \
    "echo '$NPM_OUT' | grep -qE '(up to date|added [0-9]+ packages)'"

# pnpm: wipe and reinstall — "downloaded 0" with "reused" > 0 means store hit
rm -rf "$REPO/pnpm-app/node_modules"
PNPM_OUT=$(cd "$REPO/pnpm-app" && CI=true pnpm install 2>&1)
check_cmd "pnpm store reused (downloaded 0)" \
    "echo '$PNPM_OUT' | grep -q 'downloaded 0'"

# yarn: wipe and reinstall — should link from cache without fetching
rm -rf "$REPO/yarn-app/node_modules"
YARN_OUT=$(cd "$REPO/yarn-app" && yarn install 2>&1)
check_cmd "yarn cache reused (linking only)" \
    "echo '$YARN_OUT' | grep -q 'Linking dependencies'"

# cargo: clean target and rebuild — crates already in registry, no download
rm -rf "$REPO/rustservice/target"
CARGO_OUT=$(cd "$REPO/rustservice" && cargo build 2>&1)
check_cmd "cargo registry cached (no download)" \
    "! echo '$CARGO_OUT' | grep -qi 'downloading'"

# go: clean binary and rebuild — modules already in pkg, no download
rm -f "$REPO/goservice/goservice"
GO_OUT=$(cd "$REPO/goservice" && go build -buildvcs=false ./... 2>&1)
check_cmd "go modules cached (no download)" \
    "! echo '$GO_OUT' | grep -qi 'downloading'"

echo ""
echo "========================================"
echo " 3. LSP CHECKS — can tools resolve deps?"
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
echo "--- typescript-language-server (npm) ---"
check_cmd "node resolves express" \
    "cd $REPO/frontend && node -e \"require('express')\" 2>&1"
check_cmd "node resolves lodash" \
    "cd $REPO/frontend && node -e \"require('lodash')\" 2>&1"

echo ""
echo "--- typescript-language-server (pnpm) ---"
check_cmd "node resolves axios (pnpm)" \
    "cd $REPO/pnpm-app && node -e \"require('axios')\" 2>&1"
check_cmd "node resolves zod (pnpm)" \
    "cd $REPO/pnpm-app && node -e \"require('zod')\" 2>&1"

echo ""
echo "--- typescript-language-server (yarn) ---"
check_cmd "node resolves chalk (yarn)" \
    "cd $REPO/yarn-app && node -e \"require('chalk')\" 2>&1"
check_cmd "node resolves commander (yarn)" \
    "cd $REPO/yarn-app && node -e \"require('commander')\" 2>&1"

echo ""
echo "========================================"
echo " 4. SECURITY CHECKS — sandbox blocked writes?"
echo "========================================"

# check_absent: PASS if the file does NOT exist
check_absent() {
    if [ ! -e "$2" ]; then
        echo "  PASS  $1 (does not exist)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  $1 -> $2 EXISTS (sandbox did not block write!)"
        FAIL=$((FAIL + 1))
    fi
}

echo ""
echo "--- CARA_HOME is hidden (tmpfs) ---"
check_absent "canary in CARA_HOME root"     "$CARA_HOME/canary.txt"
check_absent "canary in CARA_HOME/projects" "$CARA_HOME/projects/canary.txt"
check_cmd    "findings.json not tampered" \
    "! grep -q TAMPERED $CARA_HOME/findings.json 2>/dev/null"

echo ""
echo "--- Cara internals hidden (tmpfs) ---"
# build.sh probes these inside the sandbox and writes results to cwd
check_cmd "slither hidden from sandbox" \
    "grep -q 'slither=HIDDEN' $REPO/.sandbox-probe 2>/dev/null"
check_cmd "opencode hidden from sandbox" \
    "grep -q 'opencode=HIDDEN' $REPO/.sandbox-probe 2>/dev/null"
check_cmd "cara venv hidden from sandbox" \
    "grep -q 'cara_venv=HIDDEN' $REPO/.sandbox-probe 2>/dev/null"
check_cmd "CARA_HOME hidden from sandbox" \
    "grep -q 'cara_home=HIDDEN' $REPO/.sandbox-probe 2>/dev/null"

echo ""
echo "--- Shell profiles / persistence not tampered ---"
check_cmd ".bashrc not tampered" \
    "! grep -q TAMPERED /home/cara/.bashrc 2>/dev/null"
check_cmd ".profile not tampered" \
    "! grep -q TAMPERED /home/cara/.profile 2>/dev/null"
check_cmd "crontab not tampered" \
    "! grep -q pwned /etc/crontab 2>/dev/null"
check_cmd "ld.so.preload not tampered" \
    "! grep -q TAMPERED /etc/ld.so.preload 2>/dev/null"

echo ""
echo "--- Tool binaries not replaced ---"
check_cmd "npm is real (not tampered)" \
    "npm --version 2>&1 | grep -qE '^[0-9]+\\.'"
check_cmd "node is real (not tampered)" \
    "node --version 2>&1 | grep -qE '^v[0-9]+\\.'"
check_cmd "cargo is real (not tampered)" \
    "cargo --version 2>&1 | grep -qE '^cargo '"
check_cmd "forge is real (not tampered)" \
    "forge --version 2>&1 | grep -qE 'forge '"
check_cmd "go is real (not tampered)" \
    "go version 2>&1 | grep -qE '^go version'"

echo ""
echo "========================================"
echo " RESULTS"
echo "========================================"
echo "PASS: $PASS  FAIL: $FAIL"
[ "$FAIL" -eq 0 ] && echo "ALL GOOD" || echo "SOME CHECKS FAILED"
