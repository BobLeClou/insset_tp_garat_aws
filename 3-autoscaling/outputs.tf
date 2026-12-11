output "alb_dns_name" {
  description = "DNS public du load balancer"
  value       = aws_lb.public.dns_name
}

output "website_url" {
  description = "Site Restaurant"
  value       = "http://${aws_lb.public.dns_name}${var.alb_web_port == 80 ? "" : ":${var.alb_web_port}"}/"
}

output "netdata_url" {
  description = "Dashboard Netdata (v1 = interface servie par l'instance, sans compte Netdata Cloud)"
  value       = "http://${aws_lb.public.dns_name}:${var.alb_netdata_port}/v1/"
}

output "asg_name" {
  description = "Nom de l'Auto Scaling Group"
  value       = aws_autoscaling_group.this.name
}
