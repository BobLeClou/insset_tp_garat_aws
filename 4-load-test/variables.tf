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

variable "instance_type" {
  description = "Type de l'instance qui génère la charge (assez de CPU et de réseau pour 1500 req/s)."
  type        = string
  default     = "c5.large"
}

variable "key_name" {
  description = "Paire de clés EC2 (vockey sur AWS Academy, clé privée labsuser.pem)."
  type        = string
  default     = "vockey"
}

variable "vegeta_version" {
  description = "Version de vegeta (https://github.com/tsenart/vegeta/releases)."
  type        = string
  default     = "12.12.0"
}
