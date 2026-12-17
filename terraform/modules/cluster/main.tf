# Creates a Kubernetes cluster on AWS (EKS), with its servers in a private
# network.

# Permissions for the cluster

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
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# Cluster logs

# Create the log group first, so we control how long logs are kept.
resource "aws_cloudwatch_log_group" "cluster" {
  #checkov:skip=CKV_AWS_158:AWS already encrypts these logs. Our own key would cost about $1 a month.
  #checkov:skip=CKV_AWS_338:Keeping logs for a year costs too much for this project.
  name              = "/aws/eks/${var.cluster_name}/cluster"
  retention_in_days = var.log_retention_days
}

# The cluster

resource "aws_eks_cluster" "main" {
  #checkov:skip=CKV_AWS_39:The public endpoint lets us use kubectl from a laptop. Only the addresses in public_access_cidrs can reach it.
  #checkov:skip=CKV_AWS_38:variables.tf refuses 0.0.0.0/0, so the cluster cannot be open to everyone.
  #checkov:skip=CKV_AWS_37:The three security logs are on. The other two are only for debugging.
  #checkov:skip=CKV_AWS_58:Our own encryption key costs about $1 a month, and the cluster stores no important Secrets.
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
    bootstrap_cluster_creator_admin_permissions = true
  }

  # "audit" records who did what.
  enabled_cluster_log_types = ["api", "audit", "authenticator"]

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

resource "aws_iam_openid_connect_provider" "cluster" {
  url = aws_eks_cluster.main.identity[0].oidc[0].issuer

  client_id_list = ["sts.amazonaws.com"]

  tags = {
    Name = "${var.cluster_name}-oidc"
  }
}

# Permissions for the servers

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
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

# Lets pods get an IP address.
resource "aws_iam_role_policy_attachment" "node_cni" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

# Lets servers download images without a password.
resource "aws_iam_role_policy_attachment" "node_ecr" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# Lets us connect to servers without SSH.
resource "aws_iam_role_policy_attachment" "node_ssm" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# The servers

resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.cluster_name}-ng"
  node_role_arn   = aws_iam_role.node.arn

  # Private network only. Servers have no public address.
  subnet_ids = var.private_subnet_ids

  instance_types = var.node_instance_types

  # SPOT is much cheaper, but AWS can take the server back.
  capacity_type = var.node_capacity_type

  # Amazon Linux 2023
  ami_type = "AL2023_x86_64_STANDARD"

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
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "vpc-cni"

  # Take over the copy that EKS installs by default.
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  # No version is set, so AWS picks one that fits the cluster.
}

# Handles network traffic to services.
resource "aws_eks_addon" "kube_proxy" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "kube-proxy"

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"
}

# Name lookup inside the cluster. It needs a server to run on.
resource "aws_eks_addon" "coredns" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "coredns"

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  depends_on = [aws_eks_node_group.main]
}
