### Module Main

# Les identifiants ne sont JAMAIS écrits ici : ils viennent du profil AWS CLI
# sélectionné avec la variable d'environnement AWS_PROFILE (ex: tp_insset).
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = var.tags
  }
}

locals {
  # Map AZ => index, pour des clés stables et un découpage CIDR déterministe
  azs = { for idx, az in var.availability_zones : az => idx }

  # Les subnets privés sont décalés pour ne pas chevaucher les publics
  private_offset = 100

  # AZ qui hébergent une NAT gateway : toutes, ou seulement la première
  # (single_nat_gateway) pour économiser les crédits AWS Academy
  first_az = var.availability_zones[0]
  nat_azs = (
    !var.enable_nat_gateway ? {} :
    var.single_nat_gateway ? { (local.first_az) = 0 } : local.azs
  )
}

################################################################################
# 1. VPC
################################################################################

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.vpc_name}-vpc"
  }
}

################################################################################
# 2. Subnets publics et privés (un de chaque par AZ)
################################################################################

resource "aws_subnet" "public" {
  for_each = local.azs

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = cidrsubnet(var.vpc_cidr, var.subnet_newbits, each.value)
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.vpc_name}-public-${each.key}"
    Tier = "public"
  }
}

resource "aws_subnet" "private" {
  for_each = local.azs

  vpc_id            = aws_vpc.this.id
  availability_zone = each.key
  cidr_block        = cidrsubnet(var.vpc_cidr, var.subnet_newbits, each.value + local.private_offset)

  tags = {
    Name = "${var.vpc_name}-private-${each.key}"
    Tier = "private"
  }
}

################################################################################
# 3. Internet gateway et NAT gateways
################################################################################

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.vpc_name}-igw"
  }
}

resource "aws_eip" "nat" {
  for_each = local.nat_azs

  domain = "vpc"

  tags = {
    Name = "${var.vpc_name}-nat-${each.key}"
  }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_nat_gateway" "this" {
  for_each = local.nat_azs

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id

  tags = {
    Name = "${var.vpc_name}-nat-${each.key}"
  }

  depends_on = [aws_internet_gateway.this]
}

################################################################################
# 4. Tables de routage et routes
################################################################################

# Une seule table publique : tout le trafic sortant passe par l'internet gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.vpc_name}-public"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Une table privée par AZ : le trafic sortant passe par la NAT gateway de la même AZ
resource "aws_route_table" "private" {
  for_each = local.azs

  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.vpc_name}-private-${each.key}"
  }
}

resource "aws_route" "private_nat" {
  for_each = var.enable_nat_gateway ? local.azs : {}

  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  # NAT de la même AZ, ou l'unique NAT (première AZ) en mode single_nat_gateway
  nat_gateway_id = aws_nat_gateway.this[var.single_nat_gateway ? local.first_az : each.key].id
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private[each.key].id
}
