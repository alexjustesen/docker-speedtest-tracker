# syntax=docker/dockerfile:1.19

ARG PHP_IMAGE=serversideup/php:8.5-fpm-nginx-alpine

FROM scratch AS source
ARG RELEASE_TAG=main
ADD https://github.com/alexjustesen/speedtest-tracker.git#${RELEASE_TAG} /src

FROM ${PHP_IMAGE} AS php
USER root
RUN install-php-extensions intl

FROM php AS dependencies
WORKDIR /app

COPY --from=source /src/composer.json /src/composer.lock ./
RUN --mount=type=cache,target=/tmp/composer-cache \
    COMPOSER_CACHE_DIR=/tmp/composer-cache COMPOSER_ALLOW_SUPERUSER=1 \
    composer install --no-interaction --prefer-dist --no-dev --no-scripts --no-autoloader

COPY --from=source /src/ ./
RUN --mount=type=cache,target=/tmp/composer-cache \
    COMPOSER_CACHE_DIR=/tmp/composer-cache COMPOSER_ALLOW_SUPERUSER=1 \
    composer install --no-interaction --prefer-dist --no-dev --optimize-autoloader

FROM --platform=$BUILDPLATFORM node:26-alpine AS assets
WORKDIR /app

COPY --from=source /src/package.json /src/package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci

COPY --from=dependencies /app/ ./
RUN npm run build

FROM php AS production
ARG TARGETARCH
# Set by CI from the OOKLA_CLI_VERSION repository variable.
ARG OOKLA_CLI_VERSION

LABEL org.opencontainers.image.title="speedtest-tracker-docker" \
    org.opencontainers.image.authors="Alex Justesen (@alexjustesen)"

ENV AUTORUN_ENABLED="true" \
    PHP_OPCACHE_ENABLE="1" \
    SHOW_WELCOME_MESSAGE="false"

RUN apk add --no-cache iputils

RUN set -eu; \
    : "${OOKLA_CLI_VERSION:?Set the OOKLA_CLI_VERSION build arg, for example --build-arg OOKLA_CLI_VERSION=1.3.0}"; \
    case "${TARGETARCH}" in \
        amd64) ookla_arch=x86_64 ;; \
        arm64) ookla_arch=aarch64 ;; \
        *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    curl --fail --silent --show-error --location --retry 3 -o /tmp/speedtest-cli.tgz \
        "https://install.speedtest.net/app/cli/ookla-speedtest-${OOKLA_CLI_VERSION}-linux-${ookla_arch}.tgz"; \
    mkdir -p /usr/share/doc/ookla-speedtest; \
    tar -xzf /tmp/speedtest-cli.tgz -C /usr/bin speedtest; \
    tar -xzf /tmp/speedtest-cli.tgz -C /usr/share/doc/ookla-speedtest speedtest.md speedtest.5; \
    rm /tmp/speedtest-cli.tgz

COPY root/ /

WORKDIR /var/www/html
COPY --chown=www-data:www-data --from=dependencies \
    --exclude=.github --exclude=.devcontainer --exclude=.codex --exclude=docker --exclude=tests \
    /app/ ./
COPY --chown=www-data:www-data --from=assets /app/public/build/ ./public/build/

USER www-data
