################################################################################
# 5. Bastion SSH
#
# Les instances de l'autoscaling vivent dans les subnets privés : elles n'ont
# pas d'IP publique. Le bastion, placé dans un subnet public, sert de rebond :
#   ssh -i labsuser.pem -J ubuntu@<IP_BASTION> ubuntu@<IP_PRIVEE>
################################################################################

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

# Security group "SSH" : réutilisé par le bastion et par les machines qui
# construisent les AMI (dossier 2-ami), retrouvé grâce au module discovery.
resource "aws_security_group" "bastion" {
  name        = "${var.vpc_name}-bastion"
  description = "SSH vers le bastion"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = "${var.vpc_name}-bastion"
  }
}

resource "aws_vpc_security_group_ingress_rule" "bastion_ssh" {
  security_group_id = aws_security_group.bastion.id
  description       = "SSH"
  cidr_ipv4         = var.ssh_allowed_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "bastion_all" {
  security_group_id = aws_security_group.bastion.id
  description       = "Tout le trafic sortant"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_instance" "bastion" {
  count = var.enable_bastion ? 1 : 0

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.bastion_instance_type
  subnet_id              = aws_subnet.public[local.first_az].id
  vpc_security_group_ids = [aws_security_group.bastion.id]
  key_name               = var.key_name

  tags = {
    Name = "${var.vpc_name}-bastion"
  }
}
