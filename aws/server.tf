# Lets us open a terminal through AWS (Session Manager), without SSH or keys.
resource "aws_iam_role" "server" {
  name = "observability-server"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "session_manager" {
  role       = aws_iam_role.server.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "server" {
  name = "observability-server"
  role = aws_iam_role.server.name
}

# Newest Ubuntu 24.04 for ARM.
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id"
}

# Our data has its own disk, so the server can be replaced without losing it.
resource "aws_ebs_volume" "data" {
  availability_zone = aws_subnet.main.availability_zone
  size              = var.data_disk_gb
  type              = "gp3"
  encrypted         = true
  final_snapshot    = true # deleting the disk leaves a copy behind
  tags              = { Name = "observability-data" }
}

resource "aws_instance" "server" {
  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.main.id
  vpc_security_group_ids = [aws_security_group.server.id]
  iam_instance_profile   = aws_iam_instance_profile.server.name

  # Only for going out. A NAT gateway would hide it but costs more than the server.
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/first-boot.sh", {
    volume_id      = aws_ebs_volume.data.id
    install_docker = filebase64("${path.module}/../scripts/install-docker.sh")
  })
  user_data_replace_on_change = true

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  # Slow down when CPU credits run out, instead of charging extra.
  credit_specification { cpu_credits = "standard" }

  # The server's AWS rights can only be fetched the safe way (IMDSv2).
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # A new Ubuntu image must not silently replace the server.
  lifecycle { ignore_changes = [ami] }

  # First boot downloads Docker, so the internet must work by then.
  depends_on = [aws_route_table_association.main]

  tags = { Name = "observability" }
}

resource "aws_volume_attachment" "data" {
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.data.id
  instance_id                    = aws_instance.server.id
  stop_instance_before_detaching = true
}
