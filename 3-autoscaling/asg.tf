################################################################################
# 2. Auto Scaling Group
#
# Les instances sont lancées dans les subnets privés à partir de l'AMI resto-v2
# (nginx + site + Netdata). Elles ne sont joignables que :
#   - par l'ALB, sur 8080 (site) et 19999 (Netdata)
#   - par le bastion, en SSH
################################################################################

### Security group des instances

resource "aws_security_group" "asg" {
  name        = var.app_name
  description = "Instances ASG: trafic depuis ALB et SSH depuis bastion"
  vpc_id      = module.discovery.vpc_id

  tags = {
    Name = var.app_name
  }
}

resource "aws_vpc_security_group_ingress_rule" "asg_web" {
  security_group_id            = aws_security_group.asg.id
  description                  = "nginx depuis ALB"
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = var.web_port
  to_port                      = var.web_port
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "asg_netdata" {
  security_group_id            = aws_security_group.asg.id
  description                  = "Netdata depuis ALB"
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = var.netdata_port
  to_port                      = var.netdata_port
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "asg_ssh" {
  security_group_id            = aws_security_group.asg.id
  description                  = "SSH depuis le bastion"
  referenced_security_group_id = module.discovery.security_groups_json["${var.vpc_name}-bastion"]
  from_port                    = 22
  to_port                      = 22
  ip_protocol                  = "tcp"
}

# Sortie vers Internet (via la NAT gateway) : mises à jour, etc.
resource "aws_vpc_security_group_egress_rule" "asg_all" {
  security_group_id = aws_security_group.asg.id
  description       = "Tout le trafic sortant"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

### Launch template : le "modèle" de chaque instance

resource "aws_launch_template" "this" {
  name_prefix            = "${var.app_name}-lt-"
  image_id               = module.discovery.images_json[var.ami_name]
  instance_type          = var.instance_type
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.asg.id]
  user_data              = filebase64("${path.module}/templates/user-data.sh")
  update_default_version = true

  # Métriques CloudWatch toutes les minutes (au lieu de 5) : le scaling réagit plus vite
  monitoring {
    enabled = true
  }

  metadata_options {
    http_tokens = "required" # IMDSv2
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = var.app_name
    }
  }
}

### Auto Scaling Group

resource "aws_autoscaling_group" "this" {
  name                = "${var.app_name}-asg"
  vpc_zone_identifier = module.discovery.private_subnets
  min_size            = var.asg_min_size
  max_size            = var.asg_max_size
  desired_capacity    = var.asg_desired_capacity

  target_group_arns = [
    aws_lb_target_group.http.arn,
    aws_lb_target_group.netdata.arn,
  ]

  # Une instance qui ne répond plus au health check de l'ALB est remplacée
  health_check_type         = "ELB"
  health_check_grace_period = 120

  launch_template {
    id      = aws_launch_template.this.id
    version = aws_launch_template.this.latest_version
  }

  # Nouvelle AMI / nouveau launch template => remplacement progressif des instances
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }

  # Métriques de groupe visibles dans CloudWatch (nombre d'instances, etc.)
  enabled_metrics = [
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupMinSize",
    "GroupMaxSize",
    "GroupTotalInstances",
  ]

  tag {
    key                 = "Name"
    value               = var.app_name
    propagate_at_launch = true
  }

  lifecycle {
    # Le nombre d'instances est piloté par les policies de scaling :
    # Terraform ne doit pas le remettre à sa valeur initiale à chaque apply.
    ignore_changes = [desired_capacity]
  }
}
