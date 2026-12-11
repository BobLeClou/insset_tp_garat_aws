#!/bin/bash
# AMI v1 : nginx sur le port 8080 + site Restaurant (release GitHub)
# Suit le "Production release process" du README de restaurant-landingpage.
set -euxo pipefail

SITE_VERSION="v1.0.0"
SITE_URL="https://github.com/Lowess/restaurant-landingpage/archive/${SITE_VERSION}.tar.gz"
# Le site a été généré par Hugo avec cette URL de base : tous ses liens (css,
# js, images) pointent vers GitHub Pages. On les rend relatifs pour que nginx
# serve lui-même tout le contenu.
SITE_BASE_URL="https://lowess.github.io/restaurant-landingpage/"

# Attendre la fin du premier démarrage (cloud-init lance aussi des apt-get)
sudo cloud-init status --wait || true

export DEBIAN_FRONTEND=noninteractive
APT="sudo -E apt-get -o DPkg::Lock::Timeout=600 -y"
$APT update
$APT install nginx curl

# nginx : port 80 -> 8080
sudo sed -i \
  -e 's/listen 80 default_server;/listen 8080 default_server;/' \
  -e 's/listen \[::\]:80 default_server;/listen [::]:8080 default_server;/' \
  /etc/nginx/sites-available/default

# Installation du site dans /var/www/html
sudo rm -rf /var/www/html/*
curl -fsSL "$SITE_URL" | sudo tar xz --strip-components 1 -C /var/www/html
sudo grep -rlF "$SITE_BASE_URL" /var/www/html | xargs -r sudo sed -i "s#${SITE_BASE_URL}#/#g"

sudo nginx -t
sudo systemctl enable nginx
sudo systemctl restart nginx

# Vérification
curl -fsS -o /dev/null -w 'site HTTP %{http_code}\n' http://localhost:8080/
