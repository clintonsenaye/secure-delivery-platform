# Creates a Kubernetes cluster on AWS (EKS), with its servers in a private
# network.

data "aws_partition" "current" {}

locals {
  policy_arn_prefix = "arn:${data.aws_partition.current.partition}:iam::aws:policy"
}

# Control plane IAM

# The identity the cluster uses in AWS
resource "aws_iam_role" "cluster" {
  name               = "${var.cluster_name}-cluster"
  assume_role_policy = data.aws_iam_policy_document.cluster_assume.json
}

data "aws_iam_policy_document" "cluster_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "${local.policy_arn_prefix}/AmazonEKSClusterPolicy"
}

# Control plane logging

# Create the log group first, so we control how long logs are kept.
resource "aws_cloudwatch_log_group" "cluster" {
  #checkov:skip=CKV_AWS_158:KMS encrypting this log group needs a chargeable customer managed key. CloudWatch already encrypts at rest with an AWS owned key.
  #checkov:skip=CKV_AWS_338:One year of retention is a compliance requirement this project does not have, and audit logs are the highest volume stream EKS produces. Retention is a variable (7 days dev, 30 prod). The production answer is to ship these to S3 or a SIEM with lifecycle tiering, not to pay CloudWatch rates for twelve months.
  name              = "/aws/eks/${var.cluster_name}/cluster"
  retention_in_days = var.log_retention_days
}

# The cluster

resource "aws_eks_cluster" "this" {
  #checkov:skip=CKV_AWS_39:The public endpoint stays enabled so kubectl works from a laptop without a bastion. It is locked to var.public_access_cidrs, which is a required variable with no default. See docs/decisions.md.
  #checkov:skip=CKV_AWS_38:Checkov cannot resolve var.public_access_cidrs at scan time and assumes the worst case. The variable has a validation rule that hard rejects 0.0.0.0/0, so an open endpoint is impossible to configure in this repository. See modules/cluster/variables.tf.
  #checkov:skip=CKV_AWS_37:api, audit and authenticator are enabled. controllerManager and scheduler are operational debugging streams rather than security ones, and they are the noisiest. enabled_cluster_log_types is a variable, so a compliance regime that requires all five is a value change.
  #checkov:skip=CKV_AWS_58:Envelope encryption of Secrets is supported via var.kms_key_arn but is off by default, because a customer managed key costs about $1/month and this project has no Secrets worth protecting yet.
  name     = var.cluster_name
  role_arn = aws_iam_role.cluster.arn
  version  = var.cluster_version

  vpc_config {
    subnet_ids = var.private_subnet_ids

    # Servers reach the cluster through the private network.
    endpoint_private_access = true

    # Also reachable from the internet, but only from the addresses listed.
    endpoint_public_access = true
    public_access_cidrs    = var.public_access_cidrs
  }

  access_config {
    # Manage cluster access in Terraform.
    authentication_mode = "API"

    # Whoever creates the cluster becomes an administrator.
    bootstrap_cluster_creator_admin_permissions = var.bootstrap_creator_admin
  }

  enabled_cluster_log_types = var.enabled_cluster_log_types

  # Optional: encrypt Kubernetes Secrets with our own key. Costs about $1 a
  # month.
  dynamic "encryption_config" {
    for_each = var.kms_key_arn == null ? [] : [1]

    content {
      provider {
        key_arn = var.kms_key_arn
      }
      resources = ["secrets"]
    }
  }

  tags = {
    Name = var.cluster_name
  }

  # Permissions and logs must exist before the cluster.
  depends_on = [
    aws_iam_role_policy_attachment.cluster,
    aws_cloudwatch_log_group.cluster,
  ]
}

# Lets pods use AWS without a stored key (IRSA)

# Read the cluster's certificate, so AWS can recognise it.
data "tls_certificate" "oidc" {
  url = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "this" {
  url = aws_eks_cluster.this.identity[0].oidc[0].issuer

  client_id_list = ["sts.amazonaws.com"]

  thumbprint_list = [data.tls_certificate.oidc.certificates[0].sha1_fingerprint]

  tags = {
    Name = "${var.cluster_name}-oidc"
  }
}

# Node group IAM

# The identity each server uses in AWS
resource "aws_iam_role" "node" {
  name               = "${var.cluster_name}-node"
  assume_role_policy = data.aws_iam_policy_document.node_assume.json
}

data "aws_iam_policy_document" "node_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# Lets servers join the cluster.
resource "aws_iam_role_policy_attachment" "node_worker" {
  role       = aws_iam_role.node.name
  policy_arn = "${local.policy_arn_prefix}/AmazonEKSWorkerNodePolicy"
}

# Lets pods get an IP address.
resource "aws_iam_role_policy_attachment" "node_cni" {
  role       = aws_iam_role.node.name
  policy_arn = "${local.policy_arn_prefix}/AmazonEKS_CNI_Policy"
}

# Lets servers download images without a password.
resource "aws_iam_role_policy_attachment" "node_ecr" {
  role       = aws_iam_role.node.name
  policy_arn = "${local.policy_arn_prefix}/AmazonEC2ContainerRegistryReadOnly"
}

# Optional: connect to servers without SSH.
resource "aws_iam_role_policy_attachment" "node_ssm" {
  count = var.enable_ssm_access ? 1 : 0

  role       = aws_iam_role.node.name
  policy_arn = "${local.policy_arn_prefix}/AmazonSSMManagedInstanceCore"
}

# Managed node group

resource "aws_eks_node_group" "this" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${var.cluster_name}-ng"
  node_role_arn   = aws_iam_role.node.arn

  # Private network only. Servers have no public address.
  subnet_ids = var.private_subnet_ids

  instance_types = var.node_instance_types

  # SPOT is much cheaper, but AWS can take the server back.
  capacity_type = var.node_capacity_type

  ami_type = var.node_ami_type

  disk_size = var.node_disk_size

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  update_config {
    # Replace one server at a time.
    max_unavailable = 1
  }

  labels = var.node_labels

  tags = {
    Name = "${var.cluster_name}-ng"
  }

  lifecycle {
    # Leave this alone, so an autoscaler can change it later.
    ignore_changes = [scaling_config[0].desired_size]
  }

  # Servers need these permissions to join the cluster.
  depends_on = [
    aws_iam_role_policy_attachment.node_worker,
    aws_iam_role_policy_attachment.node_cni,
    aws_iam_role_policy_attachment.node_ecr,
  ]
}

# Core parts of the cluster

# Gives pods their IP addresses.
resource "aws_eks_addon" "vpc_cni" {
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "vpc-cni"

  # Take over the copy that EKS installs by default.
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  # No version is set, so AWS picks one that fits the cluster.
}

# Handles network traffic to services.
resource "aws_eks_addon" "kube_proxy" {
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "kube-proxy"

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"
}

# Name lookup inside the cluster. It needs a server to run on.
resource "aws_eks_addon" "coredns" {
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "coredns"

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  depends_on = [aws_eks_node_group.this]
}

# Extra cluster administrators

resource "aws_eks_access_entry" "admin" {
  for_each = toset(var.cluster_admin_principal_arns)

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = each.value
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "admin" {
  for_each = toset(var.cluster_admin_principal_arns)

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = each.value
  policy_arn    = "arn:${data.aws_partition.current.partition}:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }

  depends_on = [aws_eks_access_entry.admin]
}
