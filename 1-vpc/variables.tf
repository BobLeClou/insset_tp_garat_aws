variable "aws_region" {
  description = "Région AWS dans laquelle créer le VPC."
  type        = string
  default     = "us-east-1"
}

variable "vpc_name" {
  description = "Nom du VPC, utilisé comme préfixe de toutes les ressources (ex: mycloud => mycloud-vpc)."
  type        = string
  default     = "insset"
}

variable "vpc_cidr" {
  description = "Bloc CIDR du VPC."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr doit être un bloc CIDR IPv4 valide (ex: 10.0.0.0/16)."
  }
}

variable "availability_zones" {
  description = "Zones de disponibilité dans lesquelles créer un subnet public et un subnet privé."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]

  validation {
    condition     = alltrue([for az in var.availability_zones : can(regex("^[a-z]{2}-[a-z]{1,}-[1-2][a-f]$", az))])
    error_message = "Chaque zone doit respecter le format <region><lettre>, ex: us-east-1a."
  }
}

variable "subnet_newbits" {
  description = "Nombre de bits ajoutés au masque du VPC pour chaque subnet (8 => des /24 dans un /16)."
  type        = number
  default     = 8
}

variable "enable_nat_gateway" {
  description = "Crée une NAT gateway par AZ pour donner un accès sortant aux subnets privés (payant)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags ajoutés à toutes les ressources."
  type        = map(string)
  default     = {}
}

variable "single_nat_gateway" {
  description = "Une seule NAT gateway (dans la première AZ) partagée par tous les subnets privés, au lieu d'une par AZ. Moins cher, moins résilient."
  type        = bool
  default     = true
}

################################################################################
# Bastion
################################################################################

variable "enable_bastion" {
  description = "Crée un bastion SSH dans un subnet public pour atteindre les instances privées."
  type        = bool
  default     = true
}

variable "bastion_instance_type" {
  description = "Type d'instance du bastion."
  type        = string
  default     = "t2.micro"
}

variable "key_name" {
  description = "Nom de la paire de clés EC2 (AWS Academy fournit 'vockey', dont la clé privée est labsuser.pem)."
  type        = string
  default     = "vockey"
}

variable "ssh_allowed_cidr" {
  description = "Plage d'IP autorisée à se connecter en SSH au bastion. Mettre votre IP publique en /32 pour plus de sécurité."
  type        = string
  default     = "0.0.0.0/0"
}
