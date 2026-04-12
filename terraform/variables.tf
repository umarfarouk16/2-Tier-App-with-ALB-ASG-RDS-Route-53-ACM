# =============================================================================
# General
# =============================================================================

variable "aws_region" {
  description = "AWS region to deploy all resources into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short project name used as a prefix for all resource names."
  type        = string
  default     = "myapp"
}

variable "environment" {
  description = "Deployment environment label (e.g. production, staging)."
  type        = string
  default     = "production"
}

# =============================================================================
# Networking
# =============================================================================

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Exactly 2 availability zones to use for all multi-AZ resources."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]

  validation {
    condition     = length(var.availability_zones) == 2
    error_message = "Exactly 2 availability zones must be provided."
  }
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the 2 public subnets (used by the ALB)."
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for the 2 private subnets (used by EC2 instances)."
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "db_subnet_cidrs" {
  description = "CIDR blocks for the 2 isolated DB subnets (used by RDS, no internet route)."
  type        = list(string)
  default     = ["10.0.20.0/24", "10.0.21.0/24"]
}

variable "single_nat_gateway" {
  description = "Use a single NAT Gateway to save cost. false = one per AZ (recommended for production)."
  type        = bool
  default     = false
}

# =============================================================================
# EC2 / Auto Scaling Group
# =============================================================================

variable "ec2_instance_type" {
  description = "EC2 instance type for app servers."
  type        = string
  default     = "t2.micro"
}

variable "key_pair_name" {
  description = "EC2 Key Pair name for emergency SSH access. Leave empty to disable (use SSM Session Manager instead)."
  type        = string
  default     = ""
}

variable "asg_min_size" {
  description = "Minimum number of EC2 instances in the Auto Scaling Group."
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum number of EC2 instances in the Auto Scaling Group."
  type        = number
  default     = 6
}

variable "asg_desired_capacity" {
  description = "Desired number of EC2 instances at launch."
  type        = number
  default     = 2
}

variable "app_port" {
  description = "Port the Flask/gunicorn process listens on inside each EC2 instance."
  type        = number
  default     = 5000
}

variable "repo_url" {
  description = "Public git repository URL to clone the application from. Leave empty if you deploy files another way."
  type        = string
  default     = ""
}

# =============================================================================
# RDS (PostgreSQL)
# =============================================================================

variable "db_name" {
  description = "Name of the PostgreSQL database to create."
  type        = string
  default     = "appdb"
}

variable "db_username" {
  description = "Master username for the RDS instance."
  type        = string
  default     = "appuser"
}

variable "db_engine_version" {
  description = "MySQL engine version. Run: aws rds describe-db-engine-versions --engine mysql to list available versions."
  type        = string
  default     = "8.0"
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  description = "Initial allocated storage for RDS in GiB."
  type        = number
  default     = 20
}

variable "db_max_allocated_storage" {
  description = "Maximum storage for RDS autoscaling in GiB. Set equal to db_allocated_storage to disable."
  type        = number
  default     = 100
}

variable "db_backup_retention_days" {
  description = "Number of days to retain automated RDS backups (0 disables backups)."
  type        = number
  default     = 0
}

# =============================================================================
# ALB / TLS
# =============================================================================

variable "acm_certificate_arn" {
  description = "ARN of the existing ACM certificate for the HTTPS listener."
  type        = string
}

variable "alb_ssl_policy" {
  description = "TLS negotiation policy name for the ALB HTTPS listener."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}

# =============================================================================
# Route 53
# =============================================================================

variable "route53_zone_id" {
  description = "ID of the Route 53 hosted zone to create the DNS record in."
  type        = string
}

variable "domain_name" {
  description = "Fully-qualified domain name for the app (e.g. app.example.com)."
  type        = string
}
