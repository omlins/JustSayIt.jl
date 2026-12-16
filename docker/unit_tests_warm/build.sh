#!/usr/bin/env bash
# Builds the warm JustSayIt unit-test image (see docker/unit_tests_warm/Dockerfile,
# which extends the unit-test image built by docker/unit_tests/build.sh - rebuild that
# one first when it changes).
# Usage: bash docker/unit_tests_warm/build.sh
# The warmup layer installs the Python and Conda packages and downloads the speech
# recognition models (about 10-30 minutes).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE_NAME="justsayit-unit-tests-warm"
docker build --network host -t "${IMAGE_NAME}" "${SCRIPT_DIR}"
