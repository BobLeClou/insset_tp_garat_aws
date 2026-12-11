variable "aws_region" {
  description = "Région AWS."
  type        = string
  default     = "us-east-1"
}

variable "vpc_name" {
  description = "Nom du VPC créé dans 1-vpc (sans le suffixe -vpc)."
  type        = string
  default     = "insset"
}

variable "app_name" {
  description = "Nom de l'application, préfixe des AMI (<app_name>-v1, <app_name>-v2)."
  type        = string
  default     = "resto"
}

variable "builder_instance_type" {
  description = "Type des instances temporaires qui construisent les AMI."
  type        = string
  default     = "t2.micro"
}

variable "key_name" {
  description = "Paire de clés EC2 utilisée pour se connecter aux instances de construction."
  type        = string
  default     = "vockey"
}

variable "ssh_private_key_path" {
  description = "Chemin vers la clé privée de la paire key_name (labsuser.pem sur AWS Academy)."
  type        = string
  default     = "../../labsuser.pem"
}
