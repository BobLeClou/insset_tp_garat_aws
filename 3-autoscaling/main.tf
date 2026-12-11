### Provider definition

# Identifiants : variable d'environnement AWS_PROFILE (ex: tp_insset)
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project = var.app_name
    }
  }
}

### Module Main

# Le module discovery retrouve, grâce aux conventions de nommage, ce qui a été
# créé dans 1-vpc (VPC, subnets, SG du bastion) et dans 2-ami (AMI).
module "discovery" {
  source              = "github.com/Lowess/terraform-aws-discovery"
  aws_region          = var.aws_region
  vpc_name            = var.vpc_name
  ec2_ami_names       = [var.ami_name]
  ec2_ami_owners      = "self"
  ec2_security_groups = ["${var.vpc_name}-bastion"]
}
