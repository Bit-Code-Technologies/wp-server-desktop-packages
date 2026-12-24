# The tools that build PHP: StaticPHP at a fixed commit, with our corrections.
FROM ubuntu:22.04@sha256:f8094bc50f643efc04935a4bc01e4050c7e117cfaefc6653c8215aa876f7762f

RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
        autoconf automake autopoint bison build-essential ca-certificates cmake curl file flex gettext git gperf jq \
        libtool patchelf pkg-config python3 re2c unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*

ARG SPC_COMMIT=513f8928468453cca8231cc4d304656deee1724b
ARG PHP_URL=https://dl.static-php.dev/static-php-cli/bulk/php-8.4.12-cli-linux-x86_64.tar.gz
ARG PHP_SHA256=54558cc7433d3ca526412d8642881c1a1d8a09b964f5c409db92719bce52ce21
ARG COMPOSER_URL=https://getcomposer.org/download/2.11.4/composer.phar
ARG COMPOSER_SHA256=564e8ef1c09f08d3e3244b652e61379ee5153a8ea014debce0490ac9f81ec8de

WORKDIR /spc
COPY corrections.patch /corrections.patch
RUN git init -q && git fetch -q --depth 1 https://github.com/crazywhalecc/static-php-cli "$SPC_COMMIT" \
    && git checkout -q FETCH_HEAD && git apply /corrections.patch \
    && curl -fsSL -o /tmp/php.tar.gz "$PHP_URL" && echo "$PHP_SHA256  /tmp/php.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/php.tar.gz -C bin && rm /tmp/php.tar.gz \
    && curl -fsSL -o bin/composer "$COMPOSER_URL" && echo "$COMPOSER_SHA256  bin/composer" | sha256sum -c - \
    && chmod 755 bin/php bin/composer \
    && COMPOSER_ALLOW_SUPERUSER=1 bin/php bin/composer install --no-dev --no-interaction --quiet \
    && chmod -R a+rX /spc
