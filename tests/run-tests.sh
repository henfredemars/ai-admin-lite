#!/bin/sh
set -eu

REPO_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
IMAGE_TAG="localhost/ai-admin-lite-test:latest"

podman build -t "${IMAGE_TAG}" -f "${REPO_DIR}/tests/Containerfile" "${REPO_DIR}"
podman run --rm --dns=none "${IMAGE_TAG}"
