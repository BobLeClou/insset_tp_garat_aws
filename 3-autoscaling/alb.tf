################################################################################
# 1. Application Load Balancer
#
#   Internet :80   --> listener HTTP       --> target group resto-http    (:8080 nginx)
#   Internet :8080 --> listener monitoring --> target group resto-netdata (:19999 Netdata)
################################################################################

### Security group de l'ALB : ouvert sur Internet

resource "aws_security_group" "alb" {
  name        = "${var.app_name}-alb"
  description = "ALB public: site web et Netdata"
  vpc_id      = module.discovery.vpc_id

  tags = {
    Name = "${var.app_name}-alb"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_web" {
  security_group_id = aws_security_group.alb.id
  description       = "Site web"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = var.alb_web_port
  to_port           = var.alb_web_port
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "alb_netdata" {
  security_group_id = aws_security_group.alb.id
  description       = "Netdata"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = var.alb_netdata_port
  to_port           = var.alb_netdata_port
  ip_protocol       = "tcp"
}

# L'ALB ne parle qu'aux instances de l'ASG, sur leurs deux ports
resource "aws_vpc_security_group_egress_rule" "alb_to_web" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Vers nginx"
  referenced_security_group_id = aws_security_group.asg.id
  from_port                    = var.web_port
  to_port                      = var.web_port
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_netdata" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Vers Netdata"
  referenced_security_group_id = aws_security_group.asg.id
  from_port                    = var.netdata_port
  to_port                      = var.netdata_port
  ip_protocol                  = "tcp"
}

### Load balancer

resource "aws_lb" "public" {
  name               = "${var.app_name}-alb-public"
  internal           = false
  load_balancer_type = "application"
  subnets            = module.discovery.public_subnets
  security_groups    = [aws_security_group.alb.id]

  tags = {
    Name = "${var.app_name}-alb-public"
    Tier = "public"
  }
}

### Target groups

resource "aws_lb_target_group" "http" {
  name                 = "${var.app_name}-http"
  port                 = var.web_port
  protocol             = "HTTP"
  vpc_id               = module.discovery.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = {
    Name = "${var.app_name}-http"
  }
}

resource "aws_lb_target_group" "netdata" {
  name                 = "${var.app_name}-netdata"
  port                 = var.netdata_port
  protocol             = "HTTP"
  vpc_id               = module.discovery.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/api/v1/info"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  # Le dashboard Netdata fait beaucoup de requêtes : on garde le navigateur
  # sur la même instance, sinon les graphes sautent d'une machine à l'autre.
  stickiness {
    type            = "lb_cookie"
    enabled         = true
    cookie_duration = 3600
  }

  tags = {
    Name = "${var.app_name}-netdata"
  }
}

### Listeners

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.public.arn
  port              = var.alb_web_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.http.arn
  }
}

resource "aws_lb_listener" "netdata" {
  load_balancer_arn = aws_lb.public.arn
  port              = var.alb_netdata_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.netdata.arn
  }
}
