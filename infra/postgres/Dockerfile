FROM postgres:19.0-trixie@sha256:4ea94de574c17f0372722806c949757050fbb1cd7648410fe45d6bba275cc00e

ARG POSTGIS_VERSION=3.6.4+dfsg-2.pgdg13+1

RUN apt-get update \
    && apt-get install --yes --no-install-recommends \
        postgresql-18-postgis-3="${POSTGIS_VERSION}" \
        postgresql-18-postgis-3-scripts="${POSTGIS_VERSION}" \
    && rm -rf /var/lib/apt/lists/*

COPY initdb/ /docker-entrypoint-initdb.d/
