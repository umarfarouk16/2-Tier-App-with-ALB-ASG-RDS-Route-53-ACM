output "app_url" {
  description = "Public HTTPS URL of the application."
  value       = "https://${var.domain_name}"
}

output "alb_dns_name" {
  description = "ALB DNS name (use this if Route 53 is managed outside Terraform)."
  value       = aws_lb.main.dns_name
}

output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets (ALB)."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets (EC2 ASG)."
  value       = aws_subnet.private[*].id
}

output "db_subnet_ids" {
  description = "IDs of the isolated DB subnets (RDS)."
  value       = aws_subnet.db[*].id
}

output "rds_endpoint" {
  description = "RDS instance endpoint."
  value       = aws_db_instance.main.address
  sensitive   = true
}

output "rds_port" {
  description = "RDS instance port."
  value       = aws_db_instance.main.port
}

output "secret_arn" {
  description = "ARN of the Secrets Manager secret containing app credentials."
  value       = aws_secretsmanager_secret.app.arn
}

output "asg_name" {
  description = "Name of the Auto Scaling Group."
  value       = aws_autoscaling_group.app.name
}

output "alb_logs_bucket" {
  description = "Name of the S3 bucket storing ALB access logs."
  value       = aws_s3_bucket.alb_logs.bucket
}
