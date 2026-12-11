################################################################################
# Construction des AMI (Amazon Machine Image)
#
# Une AMI est une "photo" du disque d'une machine déjà configurée. L'autoscaling
# lance ses instances à partir de cette photo : elles démarrent donc avec nginx,
# le site et Netdata déjà installés, sans rien télécharger.
#
#   Ubuntu 24.04 --(install-website.sh)--> resto-v1 : nginx :8080 + site
#   resto-v1     --(install-netdata.sh)--> resto-v2 : v1 + Netdata :19999
#
# Pour chaque version : on lance une instance temporaire dans un subnet public,
# on y exécute le script en SSH, on en fait une AMI, puis on arrête l'instance.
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

locals {
  builder_subnet_id = module.discovery.public_subnets[0]
  ssh_sg_id         = module.discovery.security_groups_json["${var.vpc_name}-bastion"]
  private_key       = file(var.ssh_private_key_path)
}

################################################################################
# AMI v1 : site web
################################################################################

resource "aws_instance" "builder_v1" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.builder_instance_type
  subnet_id              = local.builder_subnet_id
  vpc_security_group_ids = [local.ssh_sg_id]
  key_name               = var.key_name

  tags = {
    Name = "${var.app_name}-ami-builder-v1"
  }
}

resource "terraform_data" "provision_v1" {
  triggers_replace = [aws_instance.builder_v1.id, filesha256("${path.module}/scripts/install-website.sh")]

  connection {
    type        = "ssh"
    user        = "ubuntu"
    host        = aws_instance.builder_v1.public_ip
    private_key = local.private_key
  }

  provisioner "file" {
    source      = "${path.module}/scripts/install-website.sh"
    destination = "/tmp/install.sh"
  }

  # tr retire d'éventuels \r (fichier édité sous Windows)
  provisioner "remote-exec" {
    inline = ["tr -d '\r' < /tmp/install.sh > /tmp/install-lf.sh && bash /tmp/install-lf.sh"]
  }
}

resource "aws_ami_from_instance" "v1" {
  name               = "${var.app_name}-v1"
  description        = "Ubuntu 24.04 + nginx :8080 + restaurant-landingpage"
  source_instance_id = aws_instance.builder_v1.id

  tags = {
    Name    = "${var.app_name}-v1"
    Version = "v1"
  }

  depends_on = [terraform_data.provision_v1]
}

################################################################################
# AMI v2 : site web + Netdata (construite à partir de la v1)
################################################################################

resource "aws_instance" "builder_v2" {
  ami                    = aws_ami_from_instance.v1.id
  instance_type          = var.builder_instance_type
  subnet_id              = local.builder_subnet_id
  vpc_security_group_ids = [local.ssh_sg_id]
  key_name               = var.key_name

  tags = {
    Name = "${var.app_name}-ami-builder-v2"
  }
}

resource "terraform_data" "provision_v2" {
  triggers_replace = [aws_instance.builder_v2.id, filesha256("${path.module}/scripts/install-netdata.sh")]

  connection {
    type        = "ssh"
    user        = "ubuntu"
    host        = aws_instance.builder_v2.public_ip
    private_key = local.private_key
  }

  provisioner "file" {
    source      = "${path.module}/scripts/install-netdata.sh"
    destination = "/tmp/install.sh"
  }

  provisioner "remote-exec" {
    inline = ["tr -d '\r' < /tmp/install.sh > /tmp/install-lf.sh && bash /tmp/install-lf.sh"]
  }
}

resource "aws_ami_from_instance" "v2" {
  name               = "${var.app_name}-v2"
  description        = "resto-v1 + Netdata :19999 + stress"
  source_instance_id = aws_instance.builder_v2.id

  tags = {
    Name    = "${var.app_name}-v2"
    Version = "v2"
  }

  depends_on = [terraform_data.provision_v2]
}

################################################################################
# Les instances de construction ne servent plus : on les arrête
################################################################################

resource "aws_ec2_instance_state" "builder_v1" {
  instance_id = aws_instance.builder_v1.id
  state       = "stopped"
  depends_on  = [aws_ami_from_instance.v1, aws_instance.builder_v2]
}

resource "aws_ec2_instance_state" "builder_v2" {
  instance_id = aws_instance.builder_v2.id
  state       = "stopped"
  depends_on  = [aws_ami_from_instance.v2]
}
