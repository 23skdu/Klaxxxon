#!/usr/bin/env bash
# Unified local test entry point: GDScript unit tests, Python tests, coverage gate.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

echo "=========================================================="
echo "  [1/3] GDScript unit tests (make test-unit)"
echo "=========================================================="
make test-unit

echo "=========================================================="
echo "  [2/3] Python utility tests (make test-python)"
echo "=========================================================="
make test-python

echo "=========================================================="
echo "  [3/3] Core API coverage gate (make check-coverage)"
echo "=========================================================="
make check-coverage

echo "All unified test stages completed successfully."
