variable "aws_region" {
  type        = string
  description = "AWS Region"
  default     = "us-east-1"
}

variable "vpc_name" {
  type        = string
  description = "Nom du VPC créé dans 1-vpc (sans le suffixe -vpc)"
  default     = "insset"
}

variable "app_name" {
  type        = string
  description = "Nom de l'application, préfixe de toutes les ressources"
  default     = "resto"
}

### Instances

variable "ami_name" {
  type        = string
  description = "Nom de l'AMI à lancer (construite dans 2-ami)"
  default     = "resto-v2"
}

variable "instance_type" {
  type        = string
  description = "Type des instances de l'autoscaling group"
  default     = "t2.micro"
}

variable "key_name" {
  type        = string
  description = "Paire de clés EC2 (vockey sur AWS Academy, clé privée labsuser.pem)"
  default     = "vockey"
}

### Ports

variable "web_port" {
  type        = number
  description = "Port de nginx sur les instances"
  default     = 8080
}

variable "netdata_port" {
  type        = number
  description = "Port de Netdata sur les instances"
  default     = 19999
}

variable "alb_web_port" {
  type        = number
  description = "Port public du load balancer pour le site web"
  default     = 80
}

variable "alb_netdata_port" {
  type        = number
  description = "Port public du load balancer pour Netdata"
  default     = 8080
}

### Autoscaling

variable "asg_min_size" {
  type        = number
  description = "Nombre minimum d'instances (AWS Academy limite le nombre d'instances)"
  default     = 1
}

variable "asg_max_size" {
  type        = number
  description = "Nombre maximum d'instances"
  default     = 2
}

variable "asg_desired_capacity" {
  type        = number
  description = "Nombre d'instances au premier déploiement (ensuite piloté par les policies)"
  default     = 1
}

variable "cpu_scale_out_threshold" {
  type        = number
  description = "CPU moyen (%) à partir duquel on ajoute une instance (>=)"
  default     = 20
}

variable "cpu_scale_in_threshold" {
  type        = number
  description = "CPU moyen (%) en dessous duquel on retire une instance (<)"
  default     = 20
}

variable "alarm_period" {
  type        = number
  description = "Durée (s) d'une période d'évaluation des alarmes CloudWatch"
  default     = 60
}

variable "alarm_evaluation_periods" {
  type        = number
  description = "Nombre de périodes consécutives au-delà du seuil avant déclenchement"
  default     = 2
}

variable "scaling_cooldown" {
  type        = number
  description = "Temps (s) d'attente après une action de scaling avant la suivante"
  default     = 120
}
