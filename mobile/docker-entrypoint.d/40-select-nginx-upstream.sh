#!/bin/sh
# nginx refuses to start when proxy_pass names a host that does not resolve.
# Docker Compose has a service named backend. Railway does not.
set -e
if getent hosts backend >/dev/null 2>&1; then
  cp /opt/nginx/proxy.conf /etc/nginx/conf.d/default.conf
else
  cp /opt/nginx/static.conf /etc/nginx/conf.d/default.conf
fi
