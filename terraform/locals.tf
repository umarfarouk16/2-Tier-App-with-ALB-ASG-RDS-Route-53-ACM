locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  # Derive the MySQL parameter group family from the version.
  # e.g. "8.0" -> "mysql8.0"
  db_family = "mysql${split(".", var.db_engine_version)[0]}.${split(".", var.db_engine_version)[1]}"
}
