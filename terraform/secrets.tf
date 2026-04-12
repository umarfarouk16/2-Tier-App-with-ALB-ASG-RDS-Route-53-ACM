# =============================================================================
# Random credentials (generated once; stored in Secrets Manager)
# =============================================================================

resource "random_password" "db" {
  length           = 32
  special          = true
  # Exclude characters that can break connection strings or shell env files
  override_special = "!#%&*()-_=+[]<>:?"
}

resource "random_password" "app_secret_key" {
  length  = 50
  special = false
}

# =============================================================================
# AWS Secrets Manager
# The secret version is populated after RDS is created so the endpoint is known.
# Terraform resolves this dependency automatically via the RDS resource reference.
# =============================================================================

resource "aws_secretsmanager_secret" "app" {
  name                    = "twotierapp/${local.name_prefix}/app-config"
  description             = "Flask app config: DB credentials + SECRET_KEY"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id

  secret_string = jsonencode({
    db_host     = aws_db_instance.main.address
    db_port     = tostring(aws_db_instance.main.port)
    db_name     = var.db_name
    db_username = var.db_username
    db_password = random_password.db.result
    secret_key  = random_password.app_secret_key.result
  })
}
