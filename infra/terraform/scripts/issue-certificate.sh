#!/usr/bin/env bash
# Run as root on the EDGE via Session Manager after the A record points to its EIP.
set -Eeuo pipefail
[[ $EUID -eq 0 && $(hostname) == freshcart-edge ]] || exit 2
domain=${1:?Usage: issue-certificate.sh DOMAIN CERTBOT_EMAIL}
email=${2:?Provide the Certbot contact email}
[[ $domain =~ ^[a-z0-9][a-z0-9.-]+$ && $email == *@*.* ]] || exit 2
certbot --nginx --non-interactive --agree-tos --redirect --email "$email" -d "$domain"
nginx -t
systemctl enable --now certbot.timer
certbot renew --dry-run
