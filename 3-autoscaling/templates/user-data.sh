#!/bin/bash
# Exécuté au premier démarrage de chaque instance de l'ASG.
# Publie l'identité de l'instance pour visualiser la répartition de charge :
#   curl http://<DNS_ALB>/whoami.txt
TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
meta() { curl -s -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }
echo "$(meta instance-id) $(meta placement/availability-zone) $(meta local-ipv4)" > /var/www/html/whoami.txt
