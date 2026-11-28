#!/usr/bin/bash
# Runs the numbered build steps in this folder in order. The Containerfile calls
# it once; IMAGE_NAME, IMAGE_VENDOR and BASE_IMAGE come from its build arguments.
set -euo pipefail

: "${IMAGE_NAME:?}" "${IMAGE_VENDOR:?}" "${BASE_IMAGE:?}"
export IMAGE_NAME IMAGE_VENDOR BASE_IMAGE

for step in /ctx/build/[0-9][0-9]-*.sh; do
    echo "::group:: ${step##*/}"
    bash "${step}"
    echo "::endgroup::"
done
