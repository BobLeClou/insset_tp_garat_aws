output "ami_v1_id" {
  description = "AMI v1 : nginx + site."
  value       = aws_ami_from_instance.v1.id
}

output "ami_v2_id" {
  description = "AMI v2 : nginx + site + Netdata (utilisée par l'autoscaling)."
  value       = aws_ami_from_instance.v2.id
}
