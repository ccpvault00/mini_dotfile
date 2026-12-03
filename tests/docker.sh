#!/usr/bin/env bash
# Run tests/run.sh inside old and current distros, as found on institutional servers.
# Usage: bash tests/docker.sh [image ...]   (default: the matrix below)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGES=("$@")
[ ${#IMAGES[@]} -gt 0 ] || IMAGES=(ubuntu:18.04 ubuntu:20.04 ubuntu:24.04 rockylinux:8)

failed=()
for img in "${IMAGES[@]}"; do
  echo "################ $img"
  if ! docker run --rm -v "$REPO:/repo:ro" "$img" bash /repo/tests/in_container.sh; then
    failed+=("$img")
  fi
done
echo
if [ ${#failed[@]} -eq 0 ]; then
  echo "all images passed: ${IMAGES[*]}"
else
  echo "FAILED images: ${failed[*]}"
  exit 1
fi
