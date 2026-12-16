#!/usr/bin/env bash
# Full release verification for image-to-webp.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v cl >/dev/null 2>&1; then
    export PATH="/media/alamgir/debian13-hdd/alamgir-zk/Cluster-Family/cluster-lang/bin:$PATH"
fi

echo "== static checks =="
cl check src/main.cl
cl check tests/test_core.cl

echo "== formatting =="
cl fmt --check src/
cl fmt --check tests/

echo "== unit tests =="
cl run tests/test_core.cl

echo "== build release binary (LLVM) =="
mkdir -p bin
cl build src/main.cl --llvm -o bin/cluster-image-to-webp

echo "== build CL-IL / TSan / ASan (compile + smoke) =="
TMPB="$(mktemp -d /tmp/opencode/iw-build-XXXXXX)"
trap 'rm -rf "$TMPB"' EXIT
cl build src/main.cl --clil -o "$TMPB/iw-clil"
cl build src/main.cl --tsan -o "$TMPB/iw-tsan"
cl build src/main.cl --asan -o "$TMPB/iw-asan"
"$TMPB/iw-clil" --help >/dev/null
"$TMPB/iw-tsan" --help >/dev/null
ASAN_OPTIONS=detect_leaks=0 "$TMPB/iw-asan" --help >/dev/null
"$TMPB/iw-clil" tests/fixtures/sample.png -o "$TMPB/clil.webp" --quiet
"$TMPB/iw-tsan" tests/fixtures/sample.png -o "$TMPB/tsan.webp" --quiet
ASAN_OPTIONS=detect_leaks=0 "$TMPB/iw-asan" tests/fixtures/sample.png -o "$TMPB/asan.webp" --quiet
test -f "$TMPB/clil.webp"
test -f "$TMPB/tsan.webp"
test -f "$TMPB/asan.webp"
echo "backend smoke tests passed"

echo "== CLI integration tests =="
BIN="$ROOT/bin/cluster-image-to-webp" bash tests/test_cli.sh

echo
echo "ALL RELEASE CHECKS PASSED"
