#!/usr/bin/env bash
set -euo pipefail

image=$1
arch=$2
actual=$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$image")
if [[ $actual != "linux/$arch" ]]; then
    echo "Expected linux/$arch, got $actual" >&2
    exit 1
fi

container=$(docker run -d --platform "linux/$arch" \
    -e "APP_KEY=base64:$(openssl rand -base64 32)" \
    -e APP_URL=http://localhost:8080 \
    -e DB_CONNECTION=sqlite \
    -e DB_DATABASE=/tmp/speedtest-tracker.sqlite \
    -e AUTORUN_LARAVEL_CONFIG_CACHE=false \
    "$image")

cleanup() {
    if [[ $? -ne 0 ]]; then
        docker logs "$container"
    fi
    docker rm -f "$container" >/dev/null
}
trap cleanup EXIT

for ((attempt = 1; attempt <= 60; attempt++)); do
    if docker exec "$container" sh -c '
        curl -fsS --max-time 5 http://localhost:8080/healthcheck &&
        healthcheck-queue &&
        healthcheck-schedule
    ' >/dev/null 2>&1; then
        break
    fi
    if [[ $(docker inspect --format '{{.State.Running}}' "$container") != true ]]; then
        echo "Container exited before becoming healthy" >&2
        exit 1
    fi
    if ((attempt == 60)); then
        echo "Web server, queue worker, or scheduler did not become healthy in time" >&2
        exit 1
    fi
    sleep 2
done

docker exec "$container" curl -fsSL --max-time 5 http://localhost:8080/ >/dev/null
docker exec "$container" speedtest --version
docker exec "$container" librespeed-cli --version
docker stop --time 30 "$container" >/dev/null
