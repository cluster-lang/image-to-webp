#!/usr/bin/env bash
# Copies the Cluster runtime shared library next to the release binary layout
# so the project folder works without a Cluster toolchain installation.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLROOT="${CLUSTER_ROOT:-/media/alamgir/debian13-hdd/alamgir-zk/Cluster-Family/cluster-lang}"
mkdir -p "$ROOT/lib/runtime"
cp "$CLROOT/lib/runtime/libcluster_rt.so" "$ROOT/lib/runtime/libcluster_rt.so"
echo "Bundled runtime: $ROOT/lib/runtime/libcluster_rt.so"
