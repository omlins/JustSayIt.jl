#!/usr/bin/env bash
# Builds the JustSayIt unit-test image (see docker/unit_tests/Dockerfile, which extends the
# registration-environment image built by docker/build.sh - rebuild that one first when it
# changes).
# Usage: bash docker/unit_tests/build.sh   # from the JustSayIt repository top level directory
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="justsayit-unit-tests"
docker build --network host -f "${SCRIPT_DIR}/Dockerfile" -t "${IMAGE_NAME}" "${REPO_ROOT}"
