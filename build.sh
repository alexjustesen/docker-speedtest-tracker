#!/usr/bin/env bash
set -euo pipefail

build_args=()

if [[ ${1:-} == --platform ]]; then
    if [[ $# -lt 2 || ! $2 =~ ^linux/(amd64|arm64)$ ]]; then
        echo "Usage: $0 [--platform linux/amd64|linux/arm64] [current|latest|RELEASE_TAG]" >&2
        exit 1
    fi
    build_args+=(--platform "$2")
    shift 2
fi

if [[ $# -gt 1 || ( $# -eq 1 && ! $1 =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ) ]]; then
    echo "Usage: $0 [--platform linux/amd64|linux/arm64] [current|latest|RELEASE_TAG]" >&2
    exit 1
fi
version=${1:-current}

case "$version" in
    current) release_tag=main ;;
    latest)
        release_tag=$(curl --fail --silent --show-error --retry 3 \
            https://api.github.com/repos/alexjustesen/speedtest-tracker/releases/latest |
            jq -er '.tag_name | select(type == "string" and length > 0)')
        ;;
    *) release_tag=$version ;;
esac

cd "$(dirname "$0")"
build_args+=(--build-arg "RELEASE_TAG=$release_tag" --tag "speedtest-tracker-docker:$version")
docker buildx build --pull --load "${build_args[@]}" .

echo "Image loaded as speedtest-tracker-docker:$version (upstream ref: $release_tag)"
