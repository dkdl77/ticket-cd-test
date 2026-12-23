# CD 검증 테스트용 EKS 2개와 ECR. 테스트가 끝나면 terraform destroy로 모두 지운다.
# 팀 저장소 ticket-infra의 aws/30-compute 설정(버전, 노드 종류)을 따랐다. 팀의 VPC와 EKS는 건드리지 않는다.
terraform {
  required_version = ">= 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "ap-northeast-2"

  default_tags {
    tags = {
      Organization = "OverTheUniverse"
      Project      = "TicketService"
      Owner        = "HwangGyeongYoon"
      ManagedBy    = "Terraform"
      Purpose      = "cd-test"
    }
  }
}

locals {
  # 클러스터 이름 = hky-cdtest-argocd, hky-cdtest-flux
  clusters = toset(["argocd", "flux"])

  subnets = {
    a = { az = "ap-northeast-2a", cidr = "10.90.1.0/24" }
    b = { az = "ap-northeast-2c", cidr = "10.90.2.0/24" }
  }
}

# 이미 있는 팀의 EKS용 IAM 역할을 읽기만 한다 (새 역할을 만들지 않는다)
data "aws_iam_role" "cluster" {
  name = "overtheuniverse-ticketservice-iamrole-eks-cluster"
}

data "aws_iam_role" "node" {
  name = "overtheuniverse-ticketservice-iamrole-eks-node"
}

#
# 네트워크: 테스트 전용 VPC. NAT 게이트웨이 비용이 들지 않게 공인 서브넷만 만든다
#
resource "aws_vpc" "this" {
  cidr_block           = "10.90.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "hky-cdtest-vpc" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "hky-cdtest-igw" }
}

resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = true
  tags                    = { Name = "hky-cdtest-subnet-${each.key}" }
}

resource "aws_route_table" "this" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = { Name = "hky-cdtest-rtb" }
}

resource "aws_route_table_association" "this" {
  for_each = aws_subnet.this

  subnet_id      = each.value.id
  route_table_id = aws_route_table.this.id
}

#
# EKS 2개. 두 도구를 같은 조건에서 비교하려고 설정을 똑같이 한다
#
resource "aws_eks_cluster" "this" {
  for_each = local.clusters

  name     = "hky-cdtest-${each.key}"
  version  = "1.37"
  role_arn = data.aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids              = [for s in aws_subnet.this : s.id]
    endpoint_private_access = true
    endpoint_public_access  = true
  }

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }
}

# 노드보다 먼저 설치하는 애드온
resource "aws_eks_addon" "before_node" {
  for_each = {
    for p in setproduct(local.clusters, ["vpc-cni", "kube-proxy"]) : "${p[0]}-${p[1]}" => { cluster = p[0], addon = p[1] }
  }

  cluster_name = aws_eks_cluster.this[each.value.cluster].name
  addon_name   = each.value.addon
}

resource "aws_eks_node_group" "this" {
  for_each = local.clusters

  cluster_name    = aws_eks_cluster.this[each.key].name
  node_group_name = "hky-cdtest-node"
  node_role_arn   = data.aws_iam_role.node.arn
  subnet_ids      = [for s in aws_subnet.this : s.id]

  ami_type       = "AL2023_x86_64_STANDARD"
  instance_types = ["c7i.large"]
  capacity_type  = "ON_DEMAND"
  disk_size      = 20

  scaling_config {
    desired_size = 2
    min_size     = 2
    max_size     = 2
  }

  depends_on = [aws_eks_addon.before_node, aws_route_table_association.this]
}

# 노드가 있어야 뜨는 애드온. metrics-server는 HPA와 메모리 측정에 필요하다
resource "aws_eks_addon" "after_node" {
  for_each = {
    for p in setproduct(local.clusters, ["coredns", "metrics-server"]) : "${p[0]}-${p[1]}" => { cluster = p[0], addon = p[1] }
  }

  cluster_name = aws_eks_cluster.this[each.value.cluster].name
  addon_name   = each.value.addon

  depends_on = [aws_eks_node_group.this]
}

#
# 테스트용 이미지 저장소(ECR). 팀의 실제 ECR과 이름을 나눠 둔다
#
resource "aws_ecr_repository" "this" {
  for_each = toset(["backend", "frontend"])

  name                 = "hky-cdtest-${each.key}"
  image_tag_mutability = "IMMUTABLE" # 같은 버전 번호로 다른 이미지를 덮어쓰지 못하게 한다
  force_delete         = true        # 이미지가 있어도 terraform destroy로 지운다

  tags = { Name = "hky-cdtest-${each.key}" }
}

output "cluster_names" {
  value = [for c in aws_eks_cluster.this : c.name]
}
