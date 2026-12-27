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

# CI reads the Ookla CLI version from the OOKLA_CLI_VERSION repository variable.
ookla_cli_version=${OOKLA_CLI_VERSION:-}
if [[ -z $ookla_cli_version ]] && command -v gh >/dev/null 2>&1; then
    ookla_cli_version=$(gh variable get OOKLA_CLI_VERSION --repo alexjustesen/docker-speedtest-tracker 2>/dev/null || true)
fi
if [[ ! $ookla_cli_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Set OOKLA_CLI_VERSION to the Ookla CLI version to install, for example: OOKLA_CLI_VERSION=1.3.0 $0 ${version}" >&2
    exit 1
fi

cd "$(dirname "$0")"
build_args+=(
    --build-arg "RELEASE_TAG=$release_tag"
    --build-arg "OOKLA_CLI_VERSION=$ookla_cli_version"
    --tag "speedtest-tracker-docker:$version"
)
docker buildx build --pull --load "${build_args[@]}" .

echo "Image loaded as speedtest-tracker-docker:$version (upstream ref: $release_tag, Ookla CLI: $ookla_cli_version)"
