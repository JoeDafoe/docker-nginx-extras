# docker-nginx-extras

A lightweight multi-architecture NGINX container based on Alpine Linux, built from the official NGINX source code with additional modules useful for advanced reverse-proxy configurations.

The image was originally created for reverse-proxying Microsoft Exchange services where additional NGINX functionality and fine-grained header handling were required beyond a basic NGINX setup.

## Features

- Built from official NGINX source
- Alpine Linux base image
- Multi-architecture support
  - `linux/amd64`
  - `linux/arm64`
- TLS/SSL support
- HTTP/2 support
- Real IP support
- Reverse proxy support
- Stream proxy support
- Dynamic GeoIP module
- `headers-more-nginx-module`
- `ngx_http_substitutions_filter_module`
- `envsubst`
- Custom NGINX configuration support
- Automated builds with GitHub Actions
- Automatic rebuilds when the Alpine base image changes
- Automatic tracking of new NGINX releases within the configured NGINX release series

## Docker Hub

Image:

```text
joedafoe/docker-nginx-extras
```

Pull the latest stable build:

```bash
docker pull joedafoe/docker-nginx-extras:stable
```

The `latest` tag is also published:

```bash
docker pull joedafoe/docker-nginx-extras:latest
```

## Supported architectures

The image is built as a multi-platform image for:

```text
linux/amd64
linux/arm64
```

Docker will automatically select the appropriate image for the host architecture.

## Included NGINX modules

The image includes NGINX functionality commonly required for advanced reverse-proxy configurations.

Important compiled features include:

```text
--with-compat
--with-file-aio
--with-threads

--with-http_ssl_module
--with-http_v2_module
--with-http_realip_module
--with-http_addition_module
--with-http_sub_module
--with-http_gunzip_module
--with-http_gzip_static_module
--with-http_secure_link_module
--with-http_stub_status_module
--with-http_auth_request_module
--with-http_slice_module

--with-http_geoip_module=dynamic

--with-stream
--with-stream_ssl_module
--with-stream_ssl_preread_module
--with-stream_realip_module
```

### GeoIP

The legacy NGINX HTTP GeoIP module is compiled as a dynamic module.

It can be loaded from:

```nginx
load_module /etc/nginx/modules/ngx_http_geoip_module.so;
```

Applications using the GeoIP module must provide the appropriate GeoIP database and configuration.

## Third-party modules

### headers-more-nginx-module

The image includes:

```text
openresty/headers-more-nginx-module
```

This module provides additional control over request and response headers.

Typical directives include:

```nginx
more_set_headers
more_clear_headers
more_set_input_headers
more_clear_input_headers
```

This functionality can be useful for complex reverse-proxy configurations where the standard NGINX header directives are insufficient.

### ngx_http_substitutions_filter_module

The image also includes:

```text
yaoweibin/ngx_http_substitutions_filter_module
```

This provides response-body substitution using directives such as:

```nginx
subs_filter
```

It is included for compatibility with advanced proxy configurations that require response rewriting.

## Microsoft Exchange reverse proxy

One of the primary use cases for this image is operating NGINX as a reverse proxy in front of Microsoft Exchange Server.

It can be used as part of configurations exposing services such as:

```text
Outlook on the web (OWA)
Autodiscover
Exchange ActiveSync
Exchange Web Services (EWS)
MAPI over HTTP
Outlook connectivity
```

The image itself does not automatically configure Exchange.

Correct proxy behavior depends on the NGINX configuration, Exchange configuration, DNS, TLS certificates, firewall rules, authentication settings and published Exchange virtual directories.

When deploying the image in front of Exchange, external connectivity should be validated after changes.

Microsoft's Remote Connectivity Analyzer can be used for tests such as:

```text
Outlook Connectivity
Exchange ActiveSync
ActiveSync Autodiscover
Exchange Web Services
```

## Configuration

The image contains the following default configuration locations:

```text
/etc/nginx/nginx.conf
/etc/nginx/conf.d/default.conf
/etc/nginx/mime.types
```

Custom configuration can be mounted into the container.

Example:

```yaml
services:
  nginx:
    image: joedafoe/docker-nginx-extras:stable
    container_name: nginx
    restart: unless-stopped

    ports:
      - "80:80"
      - "443:443"

    volumes:
      - ./nginx.conf:/etc/nginx/nginx.conf:ro
      - ./conf.d:/etc/nginx/conf.d:ro
      - ./certificates:/etc/nginx/certs:ro
```

Adapt paths, ports and configuration to your environment.

## Test the configuration

Before deploying a configuration, test it with:

```bash
docker run --rm \
  joedafoe/docker-nginx-extras:stable \
  nginx -t
```

Display the NGINX build information:

```bash
docker run --rm \
  joedafoe/docker-nginx-extras:stable \
  nginx -V
```

Display and validate the complete NGINX configuration:

```bash
docker run --rm \
  joedafoe/docker-nginx-extras:stable \
  nginx -T
```

## Automated updates

Images are built and published automatically using GitHub Actions.

The workflow periodically checks:

1. The digest of the configured Alpine base image
2. The latest available NGINX patch release within the configured NGINX release series

A new image is automatically built, tested and published when either upstream component changes.

Changes to the Dockerfile and relevant configuration files also trigger a build.

The workflow performs a test build before publishing the final multi-architecture image.

## Published tags

Several tag types are published.

### Stable

```text
joedafoe/docker-nginx-extras:stable
```

Tracks the most recently successfully built and tested image.

### Latest

```text
joedafoe/docker-nginx-extras:latest
```

Currently points to the latest successfully published build.

### NGINX version

Example:

```text
joedafoe/docker-nginx-extras:1.30.8
```

Tracks the current build for a specific NGINX version.

### Reproducible build tag

Builds also receive a tag containing both the NGINX version and a shortened Alpine image digest.

Example:

```text
joedafoe/docker-nginx-extras:nginx-1.30.8-alpine-012345abcdef
```

This is useful when a deployment should remain pinned to a known image rather than following a moving tag such as `stable`.

## Production recommendation

For environments where controlled updates are important, avoid automatically deploying `latest` or `stable`.

Instead:

1. Monitor the repository or Docker registry for a new image.
2. Review upstream NGINX and Alpine changes.
3. Test the new image.
4. Deploy the immutable build tag.
5. Keep the previous tag available for rollback.

For example:

```yaml
image: joedafoe/docker-nginx-extras:nginx-1.30.8-alpine-012345abcdef
```

This separates automatic image creation from production deployment.

## Build locally

Clone the repository:

```bash
git clone https://github.com/JoeDafoe/docker-nginx-extras.git
cd docker-nginx-extras
```

Build:

```bash
docker build \
  --build-arg NGINX_VERSION=1.30.8 \
  -t docker-nginx-extras:local \
  .
```

Test:

```bash
docker run --rm docker-nginx-extras:local nginx -T
```

## Build arguments

The Dockerfile currently supports build-time arguments including:

```text
NGINX_VERSION
MORE_SET_HEADER_VERSION
SUBS_FILTER_COMMIT
```

These allow important upstream components to be explicitly versioned instead of relying on unpinned development branches.

## Security

The NGINX source archive is verified before compilation using the official NGINX signing key.

The build uses separate build and runtime stages. Compilers, development headers, Git and other build tooling are not included in the final runtime image.

Only required runtime libraries are derived from the compiled binaries and modules and installed into the final Alpine image.

For production deployments:

- Keep TLS certificates outside the image.
- Do not store passwords, API keys or private keys in the image.
- Use read-only mounts for static configuration where practical.
- Review NGINX and Alpine security updates before production deployment.
- Pin production deployments to an immutable image tag when predictable rollbacks are required.

## Disclaimer

This project is an independent community-maintained Docker image.

It is not affiliated with, endorsed by, or supported by NGINX, F5, Microsoft, Alpine Linux, or the maintainers of the included third-party modules.

Exchange Server deployments vary significantly. Always validate the configuration and client connectivity in your own environment before using a new image in production.

## License

See the `LICENSE` file in this repository.

Third-party components included or compiled by this project remain subject to their respective licenses.
