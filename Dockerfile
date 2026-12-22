# syntax=docker/dockerfile:1

FROM ruby:4.0-slim-bookworm

ARG UID=1000
ARG GID=1000

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    BUNDLE_JOBS=4 \
    BUNDLE_RETRY=3 \
    BUNDLE_FROZEN=true \
    HOME=/home/app

# Chromium is used by Ferrum, and Xvfb provides the display required because the
# scraper launches Chromium in visible mode. Liberation and DejaVu fonts are
# used by the PDF renderer.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        build-essential \
        ca-certificates \
        chromium \
        fonts-dejavu-core \
        fonts-liberation \
        tini \
        xauth \
        xvfb \
    && rm -rf /var/lib/apt/lists/*

ENV APP_UID=${UID} \
    APP_GID=${GID}

RUN groupadd --gid "${GID}" app \
    && useradd --uid "${UID}" --gid "${GID}" --create-home --shell /bin/bash app

WORKDIR /app

COPY Gemfile Gemfile.lock ./
RUN gem install bundler --version 4.0.8 --no-document \
    && bundle install

COPY . .
RUN mkdir -p /app/output /tmp/substack-home \
    && chown -R app:app /app /tmp/substack-home \
    && chmod 1777 /tmp/substack-home

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod 0755 /usr/local/bin/docker-entrypoint.sh

ENTRYPOINT ["tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
CMD ["--help"]
