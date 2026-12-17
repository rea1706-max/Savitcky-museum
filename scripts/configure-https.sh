#!/usr/bin/env bash
# Installs an isolated HTTPS virtual host for Savitsky Museum without touching other sites.
# Safe to run repeatedly: a certificate is requested only when missing or near expiry.
set -euo pipefail

APP_DIR="${APP_DIR:-$HOME/savitsky-museum}"
SITE_HOST="${SITE_HOST:-savitsky.82-115-51-36.sslip.io}"
ACME_ROOT="/var/www/certbot"
NGINX_AVAILABLE="/etc/nginx/sites-available/savitsky"
NGINX_ENABLED="/etc/nginx/sites-enabled/savitsky"
CERTIFICATE="/etc/letsencrypt/live/$SITE_HOST/fullchain.pem"

if ! sudo -n true 2>/dev/null; then
  echo "HTTPS setup needs passwordless sudo for the deployment user." >&2
  exit 1
fi

if ! command -v nginx >/dev/null 2>&1; then
  sudo -n apt-get update
  sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y nginx
fi

if ! command -v certbot >/dev/null 2>&1; then
  sudo -n apt-get update
  sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y certbot
fi

sudo -n install -d -m 0755 "$ACME_ROOT" /etc/nginx/sites-available /etc/nginx/sites-enabled

# Start with an HTTP-only host so the ACME HTTP-01 challenge can be validated.
sudo -n install -m 0644 "$APP_DIR/deploy/native/nginx-savitsky-http.conf" "$NGINX_AVAILABLE"
sudo -n ln -sfn "$NGINX_AVAILABLE" "$NGINX_ENABLED"
sudo -n nginx -t
sudo -n systemctl reload nginx

needs_certificate=true
if sudo -n test -s "$CERTIFICATE" \
  && sudo -n openssl x509 -checkend 2592000 -noout -in "$CERTIFICATE" >/dev/null 2>&1; then
  needs_certificate=false
fi

if [[ "$needs_certificate" == true ]]; then
  sudo -n certbot certonly \
    --webroot \
    --webroot-path "$ACME_ROOT" \
    --cert-name "$SITE_HOST" \
    --domain "$SITE_HOST" \
    --non-interactive \
    --agree-tos \
    --register-unsafely-without-email \
    --keep-until-expiring
fi

sudo -n test -s "$CERTIFICATE"
sudo -n install -m 0644 "$APP_DIR/deploy/native/nginx-savitsky.conf" "$NGINX_AVAILABLE"
sudo -n install -d -m 0755 /etc/letsencrypt/renewal-hooks/deploy
sudo -n install -m 0755 \
  "$APP_DIR/deploy/native/reload-nginx-after-renewal.sh" \
  /etc/letsencrypt/renewal-hooks/deploy/reload-nginx
sudo -n nginx -t
sudo -n systemctl reload nginx
sudo -n systemctl enable --now certbot.timer >/dev/null 2>&1 || true

echo "HTTPS is active at https://$SITE_HOST"
