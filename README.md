# 2-Tier App — ALB · ASG · RDS · Route 53 · ACM

A production-ready 2-tier web application deployed on AWS using Terraform.
Tier 1: Flask/gunicorn on an Auto Scaling Group behind an Application Load Balancer.
Tier 2: MySQL RDS instance in isolated subnets.

---

## Architecture

```
Internet
   │
   ▼
Route 53 (DNS alias)
   │
   ▼
ACM Certificate (HTTPS/TLS)
   │
   ▼
Application Load Balancer  ──  public subnets (us-east-1a / us-east-1b)
   │  HTTP → HTTPS redirect (301)
   │  HTTPS → target group
   ▼
Auto Scaling Group
  ├── EC2 t3.micro (us-east-1a)   ◄── private subnets
  └── EC2 t3.micro (us-east-1b)       (no public IP)
         │
         │  port 3306
         ▼
    RDS MySQL db.t3.micro          ◄── isolated DB subnets
                                        (no internet route)

Supporting services (via VPC endpoints — no public internet):
  ├── Secrets Manager  (DB creds + app secret key)
  └── SSM Session Manager  (remote access to EC2)
```

---

## Prerequisites

| Tool | Version | Install |
|---|---|---|
| Terraform | >= 1.6 | https://developer.hashicorp.com/terraform/install |
| AWS CLI | v2 | https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html |
| Git | any | https://git-scm.com |

Configure AWS credentials:

```bash
aws configure
```

---

## Step 1 — Set Up Remote State Backend

Terraform state is stored in S3 with DynamoDB locking. Create these **once** before your first `terraform init`:

```bash
# Create S3 bucket
aws s3api create-bucket \
  --bucket myapp-production-tfstate-003021232742 \
  --region us-east-1

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket myapp-production-tfstate-003021232742 \
  --versioning-configuration Status=Enabled

# Enable encryption
aws s3api put-bucket-encryption \
  --bucket myapp-production-tfstate-003021232742 \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

# Create DynamoDB lock table
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region us-east-1
```

---

## Step 2 — Request an ACM Certificate

The HTTPS listener requires a certificate in the same region as the ALB.

```bash
aws acm request-certificate \
  --domain-name yourdomain.com \
  --validation-method DNS \
  --region us-east-1
```

1. Go to **AWS Console → Certificate Manager**
2. Click your pending certificate
3. Click **Create records in Route 53** (adds the DNS validation CNAME automatically)
4. Wait for status to change to **Issued** (~2–5 minutes)
5. Copy the certificate ARN — needed in Step 3

---

## Step 3 — Configure Your Variables

Edit `terraform/terraform.tfvars` with your values:

```hcl
# General
aws_region   = "us-east-1"
project_name = "myapp"
environment  = "production"

# Networking
availability_zones   = ["us-east-1a", "us-east-1b"]
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24"]
db_subnet_cidrs      = ["10.0.20.0/24", "10.0.21.0/24"]
single_nat_gateway   = true   # set false for HA (higher cost)

# EC2 / ASG
ec2_instance_type    = "t3.micro"   # free-tier eligible
key_pair_name        = ""           # leave empty — use SSM Session Manager
asg_min_size         = 2
asg_max_size         = 4
asg_desired_capacity = 2
app_port             = 5000
repo_url             = "https://github.com/your-username/your-repo.git"

# RDS (MySQL — free tier)
db_name                  = "appdb"
db_username              = "appuser"
db_engine_version        = "8.0"
db_instance_class        = "db.t3.micro"
db_allocated_storage     = 20
db_max_allocated_storage = 20
db_backup_retention_days = 0

# ALB / TLS
acm_certificate_arn = "arn:aws:acm:us-east-1:ACCOUNT_ID:certificate/CERT_ID"
alb_ssl_policy      = "ELBSecurityPolicy-TLS13-1-2-2021-06"

# Route 53
route53_zone_id = "YOUR_HOSTED_ZONE_ID"
domain_name     = "yourdomain.com"
```

---

## Step 4 — Initialise Terraform

```bash
cd terraform
terraform init
```

This downloads the AWS and random providers and connects to the S3 backend.

---

## Step 5 — Review the Plan

```bash
terraform plan
```

Review what Terraform will create. Expect ~40–50 resources.

---

## Step 6 — Deploy

```bash
terraform apply
```

Type `yes` when prompted. Deployment takes approximately 10–15 minutes, mostly waiting for:
- RDS instance to become available (~8 min)
- ALB to become active (~2 min)
- NAT Gateways (~1 min)

---

## Step 7 — Verify the Deployment

```bash
terraform output app_url       # your HTTPS domain
terraform output alb_dns_name  # ALB DNS name
```

Test the health endpoint:

```bash
curl https://yourdomain.com/health
# expected: {"status": "healthy"}
```

---

## Step 8 — Connect to EC2 via SSM Session Manager

EC2 instances are in private subnets with no public IP. Use SSM to connect — no SSH key or bastion host required.

**Via AWS Console:**
1. Go to **EC2 → Instances**
2. Select an instance
3. Click **Connect → Session Manager → Connect**

**Via AWS CLI:**
```bash
# Install the session manager plugin (one-time setup)
brew install --cask session-manager-plugin   # macOS

# Start a session
aws ssm start-session \
  --target i-INSTANCE_ID \
  --region us-east-1
```

Once connected, useful commands:

```bash
# View bootstrap log
sudo cat /var/log/app-setup.log

# Check app service status
sudo systemctl status flask-app

# View live app logs
sudo journalctl -u flask-app -f

# Check gunicorn is listening on port 5000
ss -tlnp | grep 5000
```

---

## Step 9 — How EC2 Bootstrap Works

When the ASG launches a new instance, the user_data script (`terraform/templates/user_data.sh.tpl`) runs automatically on first boot via `cloud-init`:

| Step | What happens |
|---|---|
| 1 | System packages updated (`dnf update`, install `python3 git jq`) |
| 2 | DB credentials and secret key fetched from Secrets Manager |
| 3 | Credentials written to `/etc/app.env` (root-readable only, mode 600) |
| 4 | GitHub repo cloned to `/opt/app` |
| 5 | Python venv created, `pip install -r requirements.txt` |
| 6 | `db.create_all()` runs with 5 retries (non-fatal if DB not ready) |
| 7 | `flask-app` systemd service written to `/etc/systemd/system/` |
| 8 | `systemctl enable --now flask-app` — starts the app and enables it on reboot |

The service uses `Restart=always` so it recovers automatically from crashes.
All bootstrap output is logged to `/var/log/app-setup.log`.

---

## Step 10 — Scaling

The ASG scales automatically on two metrics:

| Policy | Trigger | Effect |
|---|---|---|
| CPU tracking | Average CPU > 60% | Scale out / in |
| Request tracking | > 1000 requests/min per instance | Scale out / in |

To force a rolling replacement of all instances (e.g. after a code push):

```bash
aws autoscaling start-instance-refresh \
  --auto-scaling-group-name myapp-production-asg \
  --region us-east-1
```

New instances are launched with your latest code, old ones terminated once the new ones are healthy. Minimum 50% capacity is maintained throughout.

---

## Infrastructure Files

| File | What it creates |
|---|---|
| `main.tf` | Terraform backend (S3 + DynamoDB), AWS provider |
| `locals.tf` | Shared name prefix, common tags, DB family |
| `variables.tf` | All input variables with defaults |
| `vpc.tf` | VPC, 3-tier subnets, IGW, NAT GWs, route tables, VPC endpoints |
| `security_groups.tf` | ALB SG, EC2 SG, RDS SG, VPC endpoint SG |
| `iam.tf` | EC2 instance role (Secrets Manager, SSM, CloudWatch) |
| `secrets.tf` | Secrets Manager secret storing DB creds + app secret key |
| `rds.tf` | MySQL RDS instance, subnet group, parameter group |
| `alb.tf` | ALB, target group, HTTP→HTTPS redirect, HTTPS listener, S3 log bucket |
| `asg.tf` | Launch template, Auto Scaling Group, CPU and request scaling policies |
| `route53.tf` | Alias A record pointing to the ALB |
| `outputs.tf` | App URL, ALB DNS, RDS endpoint, secret ARN, subnet IDs |

---

## Tear Down

```bash
terraform destroy
```

Resources that need manual cleanup first:

```bash
# Empty the ALB logs bucket before destroy (Terraform can't delete a non-empty bucket)
aws s3 rm s3://myapp-production-alb-logs-ACCOUNT_ID --recursive
```

After `terraform destroy`, the Secrets Manager secret enters a 7-day recovery window.
To delete it immediately:

```bash
aws secretsmanager delete-secret \
  --secret-id twotierapp/myapp-production/app-config \
  --force-delete-without-recovery \
  --region us-east-1
```

---

## Free Tier Notes

| Resource | Free Tier Limit | This Config |
|---|---|---|
| EC2 | 750 hrs/month t3.micro | t3.micro ✅ |
| RDS | 750 hrs/month db.t3.micro, 20 GB gp2 | db.t3.micro, 20 GB ✅ |
| S3 | 5 GB storage | Logs only ✅ |

> **Note:** NAT Gateways (~$0.045/hr) and VPC Interface Endpoints (~$0.01/hr each) are **not** free tier eligible and will incur charges. Set `single_nat_gateway = true` in tfvars to halve the NAT cost.
