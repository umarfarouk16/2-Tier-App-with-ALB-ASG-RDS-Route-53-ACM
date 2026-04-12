# =============================================================================
# DB Subnet Group – spans both DB subnets across 2 AZs
# =============================================================================

resource "aws_db_subnet_group" "main" {
  name        = "${local.name_prefix}-db-subnet-group"
  description = "RDS subnet group across 2 AZs"
  subnet_ids  = aws_subnet.db[*].id

  tags = local.common_tags
}

# =============================================================================
# Parameter Group (MySQL)
# =============================================================================

resource "aws_db_parameter_group" "main" {
  name        = "${local.name_prefix}-mysql-pg"
  family      = local.db_family
  description = "Parameter group for ${local.name_prefix}"

  lifecycle {
    create_before_destroy = true
  }

  tags = local.common_tags
}

# =============================================================================
# RDS MySQL – Free Tier eligible
#   db.t3.micro · 20 GiB gp2 · Single-AZ · up to 750 hrs/month free
# =============================================================================

resource "aws_db_instance" "main" {
  identifier     = "${local.name_prefix}-db"
  engine         = "mysql"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class  # db.t3.micro

  allocated_storage = var.db_allocated_storage  # 20 GiB
  storage_type      = "gp2"                     # gp2 required for free tier

  db_name  = var.db_name
  username = var.db_username
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.main.name

  multi_az            = false  # single-AZ keeps it free-tier eligible
  publicly_accessible = false

  backup_retention_period = var.db_backup_retention_days  # 0 = disabled
  skip_final_snapshot     = true

  storage_encrypted          = true
  auto_minor_version_upgrade = true

  tags = local.common_tags
}
