# =============================================================================
# AMI – Latest Amazon Linux 2023 (x86_64)
# =============================================================================

data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# =============================================================================
# Launch Template
# =============================================================================

resource "aws_launch_template" "app" {
  name_prefix   = "${local.name_prefix}-lt-"
  image_id      = data.aws_ami.amazon_linux_2023.id
  instance_type = var.ec2_instance_type

  # Optional SSH key (prefer SSM Session Manager – no key needed)
  key_name = var.key_pair_name != "" ? var.key_pair_name : null

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2.name
  }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [aws_security_group.ec2.id]
    delete_on_termination       = true
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 20
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  # Enforce IMDSv2 (prevents SSRF-based metadata attacks)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  monitoring {
    enabled = true # detailed (1-minute) CloudWatch metrics
  }

  user_data = base64encode(templatefile("${path.module}/templates/user_data.sh.tpl", {
    secret_arn = aws_secretsmanager_secret.app.arn
    aws_region = var.aws_region
    app_port   = tostring(var.app_port)
    repo_url   = var.repo_url
  }))

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, { Name = "${local.name_prefix}-app" })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, { Name = "${local.name_prefix}-app-volume" })
  }

  lifecycle {
    create_before_destroy = true
  }
}

# =============================================================================
# Auto Scaling Group – spans both private subnets (2 AZs)
# =============================================================================

resource "aws_autoscaling_group" "app" {
  name                = "${local.name_prefix}-asg"
  vpc_zone_identifier = aws_subnet.private[*].id
  target_group_arns   = [aws_lb_target_group.app.arn]

  min_size         = var.asg_min_size
  max_size         = var.asg_max_size
  desired_capacity = var.asg_desired_capacity

  # Use ELB health checks so ASG respects /health endpoint failures
  health_check_type         = "ELB"
  health_check_grace_period = 300 # seconds to wait after launch before checking

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  # Rolling refresh: replace instances one by one when the launch template changes
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 120
    }
  }

  dynamic "tag" {
    for_each = merge(local.common_tags, { Name = "${local.name_prefix}-app" })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    # Let the ASG manage desired_capacity after initial deployment
    ignore_changes = [desired_capacity]
  }
}

# =============================================================================
# Auto Scaling Policy – Target Tracking on CPU utilization
# Scales out when average CPU > 60 %, scales in when < 60 %.
# =============================================================================

resource "aws_autoscaling_policy" "cpu" {
  name                   = "${local.name_prefix}-cpu-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 60.0
  }
}

# =============================================================================
# Auto Scaling Policy – Target Tracking on ALB request count per target
# Scales based on requests per instance (useful for IO-bound workloads).
# =============================================================================

resource "aws_autoscaling_policy" "requests" {
  name                   = "${local.name_prefix}-alb-requests-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ALBRequestCountPerTarget"
      resource_label = "${aws_lb.main.arn_suffix}/${aws_lb_target_group.app.arn_suffix}"
    }
    # Scale out when each instance handles more than 1000 requests/minute
    target_value = 1000.0
  }
}
