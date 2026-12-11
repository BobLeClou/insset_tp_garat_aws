################################################################################
# Partie 5 : injecteur de charge
#
# Une instance c5.large dans un subnet public, avec vegeta (outil de test de
# charge HTTP) installé au démarrage. On s'y connecte en SSH pour bombarder le
# load balancer à débit constant, par exemple :
#
#   echo "GET http://<DNS_ALB>/" | vegeta attack -rate=1500/s -duration=300s \
#     | tee results.bin | vegeta report -every=1s
################################################################################

# Identifiants : variable d'environnement AWS_PROFILE (ex: tp_insset)
provider "aws" {
  region = var.aws_region
}

module "discovery" {
  source              = "github.com/Lowess/terraform-aws-discovery"
  aws_region          = var.aws_region
  vpc_name            = var.vpc_name
  ec2_security_groups = ["${var.vpc_name}-bastion"]
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_instance" "vegeta" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = module.discovery.public_subnets[0]
  vpc_security_group_ids = [module.discovery.security_groups_json["${var.vpc_name}-bastion"]]
  key_name               = var.key_name

  # Changer le script recrée l'instance (sinon il ne serait pas rejoué)
  user_data_replace_on_change = true
  user_data                   = <<-EOT
    #!/bin/bash
    set -eux
    # vegeta n'est pas packagé par Ubuntu : release officielle GitHub, checksum vérifié
    V=${var.vegeta_version}
    cd /tmp
    curl -fsSLO "https://github.com/tsenart/vegeta/releases/download/v$${V}/vegeta_$${V}_linux_amd64.tar.gz"
    curl -fsSLO "https://github.com/tsenart/vegeta/releases/download/v$${V}/vegeta_$${V}_checksums.txt"
    grep " vegeta_$${V}_linux_amd64.tar.gz$" "vegeta_$${V}_checksums.txt" | sha256sum -c -
    tar xzf "vegeta_$${V}_linux_amd64.tar.gz" vegeta
    install -m 0755 vegeta /usr/local/bin/vegeta
    # Beaucoup de connexions simultanées : on relève la limite de fichiers ouverts
    echo '* soft nofile 65535' >> /etc/security/limits.conf
    echo '* hard nofile 65535' >> /etc/security/limits.conf
  EOT

  tags = {
    Name = "${var.vpc_name}-vegeta"
  }
}
