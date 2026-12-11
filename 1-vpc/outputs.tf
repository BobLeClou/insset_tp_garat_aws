output "vpc_id" {
  description = "ID du VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "Bloc CIDR du VPC."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "IDs des subnets publics, par AZ."
  value       = { for az, s in aws_subnet.public : az => s.id }
}

output "private_subnet_ids" {
  description = "IDs des subnets privés, par AZ."
  value       = { for az, s in aws_subnet.private : az => s.id }
}

output "internet_gateway_id" {
  description = "ID de l'internet gateway."
  value       = aws_internet_gateway.this.id
}

output "nat_gateway_public_ips" {
  description = "IP publiques des NAT gateways, par AZ."
  value       = { for az, eip in aws_eip.nat : az => eip.public_ip }
}

output "bastion_security_group_id" {
  description = "ID du security group SSH du bastion."
  value       = aws_security_group.bastion.id
}

output "bastion_public_ip" {
  description = "IP publique du bastion (rebond SSH vers les instances privées)."
  value       = one(aws_instance.bastion[*].public_ip)
}
