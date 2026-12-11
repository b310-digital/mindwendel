# The images are based on Alpine Linux, which uses musl as its C library.
# DNS lookups were a known problem of Alpine images: the resolver of musl did
# not repeat a query over TCP when the answer did not fit into a UDP packet.
# musl 1.2.4 (Alpine 3.18) added that, so use Alpine 3.18 or later.
#
# This file is based on these images:
#
#   - https://hub.docker.com/r/hexpm/elixir/tags?name=alpine - for the build image
#   - https://hub.docker.com/_/alpine/tags - for the release image
#   - https://pkgs.alpinelinux.org/packages - resource for finding needed packages
#   - Ex: hexpm/elixir:1.18.6-erlang-27.3.4.21-alpine-3.24.4
#
ARG ELIXIR_VERSION=1.18.6
ARG OTP_VERSION=27.3.4.21
ARG ALPINE_VERSION=3.24.4

ARG BUILDER_IMAGE="hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-alpine-${ALPINE_VERSION}"
ARG RUNNER_IMAGE="alpine:${ALPINE_VERSION}"

# This is our base image for development as well as building the production image:
FROM ${BUILDER_IMAGE} AS base

# install build dependencies
# Node.js and npm come from the Alpine repository, which ships the current LTS
# release of Node.js. bash is the shell of the development container.
RUN apk add --no-cache \
  nodejs \
  npm \
  build-base \
  inotify-tools \
  postgresql-client \
  ca-certificates \
  git \
  cmake \
  bash

# Corepack runs the pnpm release that assets/package.json pins in
# "packageManager", when pnpm runs inside assets/. The Node.js of Alpine comes
# without corepack, so npm installs it. 0.36.0 is the release that the official
# node:24 image includes.
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN npm install -g corepack@0.36.0 \
  && corepack enable

# install hex + rebar
RUN mix local.hex --force && \
  mix local.rebar --force

FROM base AS development
RUN addgroup -g 1000 elixir \
  && adduser -u 1000 -G elixir -s /bin/bash -D elixir

RUN mkdir -p /usr/local/share/npm-global && \
  chown -R elixir:elixir /usr/local/share

# Install global packages
ENV NPM_CONFIG_PREFIX=/usr/local/share/npm-global
ENV PATH=$PATH:/usr/local/share/npm-global/bin

WORKDIR /home/elixir/app
USER elixir

FROM base AS production_builder

# prepare build dir
WORKDIR /app

# set build ENV
ENV MIX_ENV="prod"
ENV NODE_ENV="production"
# This is required for arm64 builds, see https://elixirforum.com/t/mix-deps-get-memory-explosion-when-doing-cross-platform-docker-build/57157
ENV ERL_FLAGS="+JPperf true"

# Setting this env var will avoid warnings from the production config
# We could leave it as it as no effect on the build output
ENV SECRET_KEY_BASE="dummy_secret_key_base_to_avoid_warning_from_production_config"

# install mix dependencies
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# copy compile-time config files before we compile dependencies
# to ensure any relevant config change will trigger the dependencies
# to be re-compiled.
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

COPY priv priv

COPY lib lib

COPY assets assets

# Install the frontend packages. --frozen-lockfile fails the build when
# package.json and pnpm-lock.yaml differ. --prod leaves out the development
# dependencies, so node_modules contains only the packages of the bundle. pnpm
# runs inside assets/, so that corepack uses the pnpm release that
# assets/package.json pins.
RUN cd assets && pnpm install --frozen-lockfile --prod

# compile assets
RUN mix assets.deploy

# The frontend is deployed as a bundle, so the image contains no package.json
# of its packages and the SBOM scanner misses them. pnpm writes the frontend
# and its runtime dependencies to a CycloneDX file, which the scanner reads
# from the image.
# phoenix, phoenix_html and phoenix_live_view come from the Hex packages in
# deps/, so pnpm writes "file:../deps/<name>" as their version. The first jq
# call drops these entries, because the backend SBOM lists the same packages
# with their Hex version.
# pnpm 12 writes each author with the email address, such as
# "Jane Doe <jane@example.com>". The jq filter removes the addresses from every
# string except links and package IDs, and exits with an error when one
# remains, so the build fails instead of shipping an address. jq exists in this
# stage only.
RUN apk add --no-cache jq
COPY .github/scripts/sbom/strip-emails.jq /tmp/strip-emails.jq
RUN mkdir -p /sbom-manifests \
  && cd assets \
  && pnpm sbom --prod --sbom-format cyclonedx --sbom-type application \
    --out /tmp/mindwendel-frontend.raw.cdx.json \
  && jq 'del(.components[] | select(.version | startswith("file:")))' \
    /tmp/mindwendel-frontend.raw.cdx.json \
    | jq -f /tmp/strip-emails.jq > /sbom-manifests/mindwendel-frontend.cdx.json \
  && rm /tmp/mindwendel-frontend.raw.cdx.json

# Compile the release
RUN mix compile

# Changes to config/runtime.exs don't require recompiling the code
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

# A release holds no manifest of its Hex packages either. The sbom package
# writes the production dependencies from mix.lock to a CycloneDX file, with
# Erlang/OTP and Elixir, and the scanner reads it from the image.
# sbom is a development dependency, so the task runs with MIX_ENV=dev. That
# needs the development dependencies and a compiled project. The compile runs
# as its own command: the task fails to start when Mix compiles in the same
# call. This step runs after the release, so it changes nothing in it.
# --no-enhance-metadata and --no-vulnerabilities keep the task from calling
# hex.pm and osv.dev, so the file depends on mix.lock only.
# The scanner prefixes each package name with the group of the entry, such as
# hexpm/phoenix, so the first jq call drops the groups.
COPY config/dev.exs config/
RUN MIX_ENV=dev mix deps.get --only dev \
  && MIX_ENV=dev mix compile \
  && MIX_ENV=dev mix sbom.cyclonedx --only prod --no-enhance-metadata \
    --no-vulnerabilities --output /tmp/mindwendel-backend.raw.cdx.json \
  && jq 'del(.metadata.component.group, .components[].group)' \
    /tmp/mindwendel-backend.raw.cdx.json \
    | jq -f /tmp/strip-emails.jq > /sbom-manifests/mindwendel-backend.cdx.json \
  && rm /tmp/mindwendel-backend.raw.cdx.json

# start a new build stage so that the final image will only contain
# the compiled release and other runtime necessities
FROM ${RUNNER_IMAGE} AS production

# The upgrade installs the patched zlib, OpenSSL and BusyBox packages, because
# the base image still contains the releases before the security fixes.
# libstdc++ and libncursesw are the libraries the Erlang VM links against,
# and the server script waits for the database with pg_isready.
RUN apk upgrade --no-cache zlib libssl3 libcrypto3 busybox busybox-binsh ssl_client \
  && apk add --no-cache ca-certificates libstdc++ libncursesw postgresql-client

# musl handles every locale as UTF-8, so no locale has to be generated. The
# variables tell the Erlang VM to use UTF-8 for file names and the console.
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR "/app"
RUN chown nobody /app

# set runner ENV
ENV MIX_ENV="prod"

# Only copy the final release from the build stage
COPY --from=production_builder --chown=nobody:root /app/_build/${MIX_ENV}/rel/mindwendel ./
COPY --from=production_builder /sbom-manifests/ /usr/share/mindwendel/

USER nobody

CMD ["/app/bin/server"]