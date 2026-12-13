# syntax=docker/dockerfile:1

FROM alpine:3.24 AS builder

ARG NGINX_VERSION=1.30.8
ARG MORE_SET_HEADER_VERSION=0.41
ARG GEOIP2_VERSION=3.4
ARG SUBS_FILTER_COMMIT=e12e965ac1837ca709709f9a26f572a54d83430e

ARG NGINX_HOST=nginx.org
ARG GITHUB_HOST=github.com

ENV PATH="/usr/local/bin:${PATH}"

WORKDIR /tmp

# ------------------------------------------------------------
# Build dependencies
# ------------------------------------------------------------

RUN set -eux; \
    apk add \
        --no-cache \
        --virtual .build-deps \
        alpine-sdk \
        curl \
        geoip-dev \
        libmaxminddb-dev \
        git \
        gnupg \
        gettext \
        linux-headers \
        openssl-dev \
        pax-utils \
        pcre2-dev \
        pkgconf \
        zlib-dev; \
    mkdir -p \
        /usr/src \
        /build-output

# ------------------------------------------------------------
# Download and verify NGINX
# ------------------------------------------------------------

RUN set -eux; \
    echo "=== Downloading NGINX ${NGINX_VERSION} ==="; \
    curl -fSL --retry 3 \
      -o "/tmp/nginx-${NGINX_VERSION}.tar.gz" \
      "https://${NGINX_HOST}/download/nginx-${NGINX_VERSION}.tar.gz"; \
    \
    echo "=== Downloading NGINX signature ==="; \
    curl -fSL --retry 3 \
      -o "/tmp/nginx-${NGINX_VERSION}.tar.gz.asc" \
      "https://${NGINX_HOST}/download/nginx-${NGINX_VERSION}.tar.gz.asc"; \
    \
    echo "=== Initializing GPG ==="; \
    export GNUPGHOME="$(mktemp -d)"; \
    chmod 700 "${GNUPGHOME}"; \
    \
    echo "=== Downloading trusted NGINX signing keys ==="; \
    for key in pluknet arut; do \
      curl -fSL --retry 3 \
        -o "/tmp/${key}.key" \
        "https://${NGINX_HOST}/keys/${key}.key"; \
    done; \
    \
    echo "=== Verifying trusted key fingerprints ==="; \
    for entry in \
      "pluknet:D6786CE303D9A9022998DC6CC8464D549AF75C0A" \
      "arut:43387825DDB1BB97EC36BA5D007C8D7C15D87369"; \
    do \
      key="${entry%%:*}"; \
      expected="${entry#*:}"; \
      actual="$( \
        gpg --batch --with-colons \
          --show-keys "/tmp/${key}.key" \
        | awk -F: '$1 == "fpr" {print $10; exit}' \
      )"; \
      echo "${key}: ${actual}"; \
      test "${actual}" = "${expected}"; \
      gpg --batch --import "/tmp/${key}.key"; \
    done; \
    \
    echo "=== Verifying NGINX signature ==="; \
    gpg --batch --verify \
      "/tmp/nginx-${NGINX_VERSION}.tar.gz.asc" \
      "/tmp/nginx-${NGINX_VERSION}.tar.gz"; \
    \
    echo "=== Extracting NGINX ==="; \
    tar -xzf "/tmp/nginx-${NGINX_VERSION}.tar.gz" \
      -C /usr/src; \
    \
    echo "=== Cleaning up ==="; \
    rm -rf \
      "${GNUPGHOME}" \
      /tmp/pluknet.key \
      /tmp/arut.key; \
    \
    test -d "/usr/src/nginx-${NGINX_VERSION}"; \
    echo "=== NGINX source verification successful ==="

# ------------------------------------------------------------
# headers-more
# ------------------------------------------------------------

RUN set -eux; \
    curl \
        --fail \
        --show-error \
        --location \
        --retry 3 \
        --output /tmp/headers-more.tar.gz \
        "https://${GITHUB_HOST}/openresty/headers-more-nginx-module/archive/v${MORE_SET_HEADER_VERSION}.tar.gz"; \
    \
    tar \
        -xzf /tmp/headers-more.tar.gz \
        -C /tmp; \
    \
    test -f \
        "/tmp/headers-more-nginx-module-${MORE_SET_HEADER_VERSION}/config"

# ------------------------------------------------------------
# substitutions-filter
# ------------------------------------------------------------

RUN set -eux; \
    git clone \
        "https://${GITHUB_HOST}/yaoweibin/ngx_http_substitutions_filter_module.git" \
        /tmp/ngx_http_substitutions_filter_module; \
    \
    git \
        -C /tmp/ngx_http_substitutions_filter_module \
        checkout \
        --detach \
        "${SUBS_FILTER_COMMIT}"; \
    \
    test -f \
        /tmp/ngx_http_substitutions_filter_module/config

# ------------------------------------------------------------
# GeoIP2 module
# ------------------------------------------------------------

RUN set -eux; \
    curl \
      --fail \
      --show-error \
      --location \
      --retry 3 \
      --output /tmp/geoip2.tar.gz \
      "https://github.com/leev/ngx_http_geoip2_module/archive/refs/tags/${GEOIP2_VERSION}.tar.gz"; \
    \
    tar -xzf /tmp/geoip2.tar.gz -C /tmp; \
    \
    test -f \
      "/tmp/ngx_http_geoip2_module-${GEOIP2_VERSION}/config"


# ------------------------------------------------------------
# Configure NGINX
# ------------------------------------------------------------

RUN set -eux; \
    cd "/usr/src/nginx-${NGINX_VERSION}"; \
    \
    ./configure \
        --prefix=/etc/nginx \
        --sbin-path=/usr/sbin/nginx \
        --modules-path=/usr/lib/nginx/modules \
        --conf-path=/etc/nginx/nginx.conf \
        --error-log-path=/var/log/nginx/error.log \
        --http-log-path=/var/log/nginx/access.log \
        --pid-path=/var/run/nginx.pid \
        --lock-path=/var/run/nginx.lock \
        --http-client-body-temp-path=/var/cache/nginx/client_temp \
        --http-proxy-temp-path=/var/cache/nginx/proxy_temp \
        --user=nginx \
        --group=nginx \
        --with-compat \
        --with-file-aio \
        --with-threads \
        --with-http_ssl_module \
        --with-http_v2_module \
        --with-http_realip_module \
        --with-http_addition_module \
        --with-http_sub_module \
        --with-http_gunzip_module \
        --with-http_gzip_static_module \
        --with-http_secure_link_module \
        --with-http_stub_status_module \
        --with-http_auth_request_module \
        --with-http_slice_module \
        --with-http_geoip_module=dynamic \
        --add-dynamic-module="/tmp/ngx_http_geoip2_module-${GEOIP2_VERSION}" \
        --with-stream \
        --with-stream_ssl_module \
        --with-stream_ssl_preread_module \
        --with-stream_realip_module \
        --add-module="/tmp/headers-more-nginx-module-${MORE_SET_HEADER_VERSION}" \
        --add-module="/tmp/ngx_http_substitutions_filter_module"; \
    \
    test -f \
        "/usr/src/nginx-${NGINX_VERSION}/objs/Makefile"

# ------------------------------------------------------------
# Build and install NGINX
# ------------------------------------------------------------

RUN set -eux; \
    cd "/usr/src/nginx-${NGINX_VERSION}"; \
    \
    make -j"$(getconf _NPROCESSORS_ONLN)"; \
    make install; \
    \
    test -x /usr/sbin/nginx; \
    \
    test -s \
        /usr/lib/nginx/modules/ngx_http_geoip_module.so; \
    test -s \
        /usr/lib/nginx/modules/ngx_http_geoip2_module.so


# ------------------------------------------------------------
# Prepare filesystem
# ------------------------------------------------------------

RUN set -eux; \
    mkdir -p \
        /etc/nginx/conf.d \
        /var/log/nginx \
        /var/cache/nginx/client_temp \
        /var/cache/nginx/proxy_temp \
        /var/run \
        /usr/share/nginx/html \
        /var/www/html; \
    \
    install \
        -m 644 \
        "/usr/src/nginx-${NGINX_VERSION}/html/index.html" \
        /usr/share/nginx/html/index.html; \
    \
    install \
        -m 644 \
        "/usr/src/nginx-${NGINX_VERSION}/html/50x.html" \
        /usr/share/nginx/html/50x.html; \
    \
    install \
        -m 644 \
        "/usr/src/nginx-${NGINX_VERSION}/conf/mime.types" \
        /etc/nginx/mime.types; \
    \
    ln -sfn \
        /usr/lib/nginx/modules \
        /etc/nginx/modules; \
    \
    ln -sf \
        /dev/stdout \
        /var/log/nginx/access.log; \
    \
    ln -sf \
        /dev/stderr \
        /var/log/nginx/error.log; \
    \
    strip /usr/sbin/nginx; \
    \
    find /usr/lib/nginx/modules \
        -type f \
        -name '*.so' \
        -exec strip {} +; \
    \
    install \
        -m 755 \
        /usr/bin/envsubst \
        /usr/local/bin/envsubst

# ------------------------------------------------------------
# Determine runtime dependencies
# Includes dynamic GeoIP module dependencies
# ------------------------------------------------------------

RUN set -eux; \
    run_deps="$( \
        scanelf \
            --needed \
            --nobanner \
            /usr/sbin/nginx \
            /usr/lib/nginx/modules/*.so \
            /usr/local/bin/envsubst \
        | awk '{ gsub(/,/, "\nso:", $2); print "so:" $2 }' \
        | sort -u \
        | xargs -r apk info --installed \
        | sort -u \
    )"; \
    \
    test -n "${run_deps}"; \
    \
    printf '%s\n' ${run_deps} \
        | sort -u \
        > /build-output/runtime-packages.txt; \
    \
    echo "Runtime dependencies:"; \
    cat /build-output/runtime-packages.txt

# ------------------------------------------------------------
# Validate builder
# ------------------------------------------------------------

RUN set -eux; \
    test -x /usr/sbin/nginx; \
    test -x /usr/local/bin/envsubst; \
    test -s /etc/nginx/mime.types; \
    test -s /usr/lib/nginx/modules/ngx_http_geoip_module.so; \
    nginx -V


# ============================================================
# Runtime
# ============================================================

FROM alpine:3.24 AS runtime

ARG NGINX_VERSION=1.30.8

LABEL org.opencontainers.image.title="docker-nginx-extras"
LABEL org.opencontainers.image.description="NGINX reverse proxy with Exchange and GeoIP extras"
LABEL org.opencontainers.image.version="${NGINX_VERSION}"

ENV PATH="/usr/local/bin:${PATH}"

WORKDIR /var/www/html

# ------------------------------------------------------------
# Runtime dependencies
# ------------------------------------------------------------

COPY --from=builder \
    /build-output/runtime-packages.txt \
    /tmp/runtime-packages.txt

RUN set -eux; \
    apk add \
        --no-cache \
        $(cat /tmp/runtime-packages.txt) \
        ca-certificates \
        curl; \
    \
    rm -f /tmp/runtime-packages.txt; \
    \
    addgroup -S nginx; \
    adduser \
        -D \
        -S \
        -h /var/cache/nginx \
        -s /sbin/nologin \
        -G nginx \
        nginx

# ------------------------------------------------------------
# Copy build artifacts
# ------------------------------------------------------------

COPY --from=builder /usr/sbin/nginx /usr/sbin/nginx
COPY --from=builder /usr/lib/nginx /usr/lib/nginx
COPY --from=builder /usr/local/bin/envsubst /usr/local/bin/envsubst
COPY --from=builder /usr/share/nginx /usr/share/nginx
COPY --from=builder /etc/nginx/mime.types /etc/nginx/mime.types

# ------------------------------------------------------------
# Runtime filesystem
# ------------------------------------------------------------

RUN set -eux; \
    mkdir -p \
        /etc/nginx/conf.d \
        /var/log/nginx \
        /var/cache/nginx/client_temp \
        /var/cache/nginx/proxy_temp \
        /var/run \
        /var/www/html; \
    \
    ln -sfn \
        /usr/lib/nginx/modules \
        /etc/nginx/modules; \
    \
    ln -sf \
        /dev/stdout \
        /var/log/nginx/access.log; \
    \
    ln -sf \
        /dev/stderr \
        /var/log/nginx/error.log; \
    \
    chown -R \
        nginx:nginx \
        /var/cache/nginx \
        /var/www/html

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------

COPY conf/nginx.conf /etc/nginx/nginx.conf
COPY conf/nginx.vh.default.conf /etc/nginx/conf.d/default.conf

# ------------------------------------------------------------
# Final validation
# ------------------------------------------------------------

RUN set -eux; \
    test -x /usr/sbin/nginx; \
    test -x /usr/local/bin/envsubst; \
    test -s /etc/nginx/mime.types; \
    test -s /etc/nginx/nginx.conf; \
    test -s /etc/nginx/conf.d/default.conf; \
    test -s /usr/lib/nginx/modules/ngx_http_geoip_module.so; \
    nginx -V; \
    nginx -T

EXPOSE 80 443

STOPSIGNAL SIGQUIT

CMD ["nginx", "-g", "daemon off;"]
