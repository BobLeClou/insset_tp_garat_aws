#!/bin/bash
# AMI v2 = AMI v1 + Netdata (monitoring temps réel sur le port 19999)
#        + stress (outil pour charger le CPU et tester l'autoscaling)
set -euxo pipefail

sudo cloud-init status --wait || true

export DEBIAN_FRONTEND=noninteractive
APT="sudo -E apt-get -o DPkg::Lock::Timeout=600 -y"
$APT update
$APT install netdata stress

# Le paquet Ubuntu n'écoute que sur 127.0.0.1 : on ouvre sur toutes les
# interfaces pour que le load balancer puisse joindre le port 19999.
# (L'accès reste filtré par le security group : seul l'ALB peut y accéder.)
CONF=/etc/netdata/netdata.conf
if grep -qE '^\s*bind socket to IP' "$CONF"; then
  sudo sed -i -E 's/^(\s*bind socket to IP\s*=\s*).*/\10.0.0.0/' "$CONF"
else
  printf '\n[web]\n\tbind to = *\n' | sudo tee -a "$CONF"
fi

sudo systemctl enable netdata
sudo systemctl restart netdata

# Vérification (Netdata met quelques secondes à démarrer)
for i in $(seq 1 30); do
  if curl -fsS -o /dev/null http://localhost:19999/api/v1/info; then
    echo "netdata OK"
    break
  fi
  sleep 2
done
curl -fsS -o /dev/null -w 'netdata HTTP %{http_code}\n' http://localhost:19999/api/v1/info
# Netdata doit écouter sur toutes les interfaces, pas seulement 127.0.0.1
sudo ss -ltnp | grep ':19999'
sudo ss -ltn | grep -qE '(0\.0\.0\.0|\*|\[::\]):19999'
curl -fsS -o /dev/null -w 'site HTTP %{http_code}\n' http://localhost:8080/
