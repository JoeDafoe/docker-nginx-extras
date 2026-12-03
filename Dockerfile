FROM alpine:3.24

# ------------------------------------------------------------
# Build arguments
# ------------------------------------------------------------

ARG NGINX_VERSION=1.30.8
ARG MORE_SET_HEADER_VERSION=0.41
ARG FANCYINDEX=0.6.0
ARG SUBS_FILTER_COMMIT=e12e965ac1837ca709709f9a26f572a54d83430e
ARG OTEL_REF=v0.1.2

# ------------------------------------------------------------
# Environment
# ------------------------------------------------------------

ENV PATH="/usr/local/bin:${PATH}"

WORKDIR /var/www/html

# ------------------------------------------------------------
# Build NGINX, third-party modules and OpenTelemetry
# ------------------------------------------------------------

RUN set -eux; \
    \
    addgroup -S nginx; \
    adduser \
        -D \
        -S \
        -h /var/cache/nginx \
        -s /sbin/nologin \
        -G nginx \
        nginx; \
    \
    apk add \
        --no-cache \
        --virtual .build-deps \
        alpine-sdk \
        bash \
        c-ares-dev \
        cmake \
        curl \
        gd-dev \
        geoip-dev \
        git \
        gnupg \
        libxslt-dev \
        linux-headers \
        musl-dev \
        openssl-dev \
        pax-utils \
        pcre2-dev \
        pkgconf \
        zlib-dev; \
    \
    mkdir -p /usr/src; \
    cd /tmp; \
    \
    curl \
        --fail \
        --show-error \
        --location \
        --retry 3 \
        --output "nginx-${NGINX_VERSION}.tar.gz" \
        "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz"; \
    \
    curl \
        --fail \
        --show-error \
        --location \
        --retry 3 \
        --output "nginx-${NGINX_VERSION}.tar.gz.asc" \
        "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz.asc"; \
    \
    export GNUPGHOME="$(mktemp -d)"; \
    \
    curl \
        --fail \
        --show-error \
        --location \
        --retry 3 \
        --output /tmp/nginx-signing.key \
        "https://nginx.org/keys/pluknet.key"; \
    \
    fingerprint="$( \
        gpg \
            --batch \
            --with-colons \
            --show-keys \
            /tmp/nginx-signing.key \
        | awk -F: '$1 == "fpr" {print $10; exit}' \
    )"; \
    \
    test "${fingerprint}" = "D6786CE303D9A9022998DC6CC8464D549AF75C0A"; \
    \
    gpg \
        --batch \
        --import \
        /tmp/nginx-signing.key; \
    \
    gpg \
        --batch \
        --verify \
        "nginx-${NGINX_VERSION}.tar.gz.asc" \
        "nginx-${NGINX_VERSION}.tar.gz"; \
    \
    rm -rf \
        "${GNUPGHOME}" \
        /tmp/nginx-signing.key; \
    \
    tar \
        -xzf "nginx-${NGINX_VERSION}.tar.gz" \
        -C /usr/src; \
    \
    git clone \
        "https://github.com/yaoweibin/ngx_http_substitutions_filter_module.git" \
        /tmp/ngx_http_substitutions_filter_module; \
    \
    git \
        -C /tmp/ngx_http_substitutions_filter_module \
        checkout \
        --detach \
        "${SUBS_FILTER_COMMIT}"; \
    \
    curl \
        --fail \
        --show-error \
        --location \
        --retry 3 \
        --output /tmp/headers-more.tar.gz \
        "https://github.com/openresty/headers-more-nginx-module/archive/v${MORE_SET_HEADER_VERSION}.tar.gz"; \
    \
    tar \
        -xzf /tmp/headers-more.tar.gz \
        -C /tmp; \
    \
    curl \
        --fail \
        --show-error \
        --location \
        --retry 3 \
        --output /tmp/fancyindex.tar.xz \
        "https://github.com/aperezdc/ngx-fancyindex/releases/download/v${FANCYINDEX}/ngx-fancyindex-${FANCYINDEX}.tar.xz"; \
    \
    tar \
        -xf /tmp/fancyindex.tar.xz \
        -C /tmp; \
    \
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
        --http-fastcgi-temp-path=/var/cache/nginx/fastcgi_temp \
        --http-uwsgi-temp-path=/var/cache/nginx/uwsgi_temp \
        --http-scgi-temp-path=/var/cache/nginx/scgi_temp \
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
        --with-http_dav_module \
        --with-http_flv_module \
        --with-http_mp4_module \
        --with-http_gunzip_module \
        --with-http_gzip_static_module \
        --with-http_random_index_module \
        --with-http_secure_link_module \
        --with-http_stub_status_module \
        --with-http_auth_request_module \
        --with-http_slice_module \
        --with-http_xslt_module=dynamic \
        --with-http_image_filter_module=dynamic \
        --with-http_geoip_module=dynamic \
        --with-stream \
        --with-stream_ssl_module \
        --with-stream_ssl_preread_module \
        --with-stream_realip_module \
        --with-stream_geoip_module=dynamic \
        --with-mail \
        --with-mail_ssl_module \
        --add-module="/tmp/headers-more-nginx-module-${MORE_SET_HEADER_VERSION}" \
        --add-module="/tmp/ngx-fancyindex-${FANCYINDEX}" \
        --add-module="/tmp/ngx_http_substitutions_filter_module"; \
    \
    cd /tmp; \
    \
    git clone \
        --depth 1 \
        "https://github.com/nginx/nginx-otel.git" \
        /tmp/nginx-otel; \
    \
    git \
        -C /tmp/nginx-otel \
        fetch \
        --depth 1 \
        origin \
        "refs/tags/${OTEL_REF}:refs/tags/${OTEL_REF}"; \
    \
    git \
        -C /tmp/nginx-otel \
        checkout \
        --detach \
        "${OTEL_REF}"; \
    \
    cmake \
        -S /tmp/nginx-otel \
        -B /tmp/nginx-otel/build \
        -DNGX_OTEL_NGINX_BUILD_DIR="/usr/src/nginx-${NGINX_VERSION}/objs" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_FLAGS="-D_LARGEFILE64_SOURCE" \
        -DCMAKE_CXX_FLAGS="-D_LARGEFILE64_SOURCE"; \
    \
    cmake \
        --build /tmp/nginx-otel/build \
        --parallel "$(getconf _NPROCESSORS_ONLN)"; \
    \
    cd "/usr/src/nginx-${NGINX_VERSION}"; \
    \
    make -j"$(getconf _NPROCESSORS_ONLN)"; \
    make install; \
    \
    mkdir -p /usr/lib/nginx/modules; \
    \
    install \
        -m 755 \
        /tmp/nginx-otel/build/ngx_otel_module.so \
        /usr/lib/nginx/modules/ngx_otel_module.so; \
    \
    mkdir -p \
        /etc/nginx/conf.d \
        /var/log/nginx \
        /var/cache/nginx/client_temp \
        /var/cache/nginx/proxy_temp \
        /var/cache/nginx/fastcgi_temp \
        /var/cache/nginx/uwsgi_temp \
        /var/cache/nginx/scgi_temp \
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
    apk add \
        --no-cache \
        --virtual .gettext \
        gettext; \
    \
    cp \
        /usr/bin/envsubst \
        /tmp/envsubst; \
    \
    runDeps="$( \
        scanelf \
            --needed \
            --nobanner \
            /usr/sbin/nginx \
            /usr/lib/nginx/modules/*.so \
            /tmp/envsubst \
        | awk '{ gsub(/,/, "\nso:", $2); print "so:" $2 }' \
        | sort -u \
        | xargs -r apk info --installed \
        | sort -u \
    )"; \
    \
    echo "Runtime dependencies: ${runDeps}"; \
    \
    test -n "${runDeps}"; \
    \
    apk add \
        --no-cache \
        --virtual .nginx-rundeps \
        ${runDeps} \
        apache2-utils \
        curl; \
    \
    apk del \
        .build-deps \
        .gettext; \
    \
    install \
        -m 755 \
        /tmp/envsubst \
        /usr/local/bin/envsubst; \
    \
    rm -rf \
        /root/.cache \
        /tmp/* \
        "/usr/src/nginx-${NGINX_VERSION}"; \
    \
    chown -R \
        nginx:nginx \
        /var/cache/nginx \
        /var/www/html

# ------------------------------------------------------------
# NGINX configuration
# ------------------------------------------------------------

COPY conf/nginx.conf /etc/nginx/nginx.conf
COPY conf/nginx.vh.default.conf /etc/nginx/conf.d/default.conf

# ------------------------------------------------------------
# Validate configuration, binary and modules
# ------------------------------------------------------------

RUN set -eux; \
    nginx -V; \
    nginx -t; \
    test -x /usr/sbin/nginx; \
    test -s /usr/lib/nginx/modules/ngx_otel_module.so; \
    test -x /usr/local/bin/envsubst; \
    scanelf \
        --needed \
        --nobanner \
        /usr/sbin/nginx \
        /usr/lib/nginx/modules/*.so \
        /usr/local/bin/envsubst

# ------------------------------------------------------------
# Container configuration
# ------------------------------------------------------------

EXPOSE 80 443

STOPSIGNAL SIGQUIT

CMD ["nginx", "-g", "daemon off;"]
