#!/bin/bash
# EC2 User Data / bootstrap script
# Tested on Amazon Linux 2023 / Ubuntu 22.04
# ---------------------------------------------------------------------------
# Set these environment variables before sourcing, or export them from
# a secrets manager (AWS Secrets Manager, Parameter Store, etc.).
# ---------------------------------------------------------------------------

set -euo pipefail

APP_DIR="/opt/app"
APP_USER="appuser"
REPO_URL="${REPO_URL:-}"          # optional: git clone URL
PYTHON="python3"

# ---------------------------------------------------------------------------
# 1. System packages
# ---------------------------------------------------------------------------
if command -v dnf &>/dev/null; then
    dnf update -y
    dnf install -y python3 python3-pip git
elif command -v apt-get &>/dev/null; then
    apt-get update -y
    apt-get install -y python3 python3-pip git
fi

# ---------------------------------------------------------------------------
# 2. App user
# ---------------------------------------------------------------------------
id -u "$APP_USER" &>/dev/null || useradd -r -s /sbin/nologin "$APP_USER"

# ---------------------------------------------------------------------------
# 3. Deploy application
# ---------------------------------------------------------------------------
mkdir -p "$APP_DIR"

if [[ -n "$REPO_URL" ]]; then
    git clone "$REPO_URL" "$APP_DIR"
else
    # If running from local file upload, files are already in $APP_DIR
    echo "Skipping git clone – deploy files manually to $APP_DIR"
fi

chown -R "$APP_USER":"$APP_USER" "$APP_DIR"

# ---------------------------------------------------------------------------
# 4. Python virtual environment & dependencies
# ---------------------------------------------------------------------------
$PYTHON -m venv "$APP_DIR/venv"
"$APP_DIR/venv/bin/pip" install --upgrade pip
"$APP_DIR/venv/bin/pip" install -r "$APP_DIR/requirements.txt"

# ---------------------------------------------------------------------------
# 5. Environment variables (pulled from EC2 instance metadata or SSM)
# ---------------------------------------------------------------------------
# Export these before starting the app; example using a plain /etc/app.env
# file (in production prefer AWS Secrets Manager or Parameter Store).
cat > /etc/app.env <<EOF
SECRET_KEY=${SECRET_KEY:-change-me}
DB_USER=${DB_USER:-admin}
DB_PASSWORD=${DB_PASSWORD:-password}
DB_HOST=${DB_HOST:-localhost}
DB_PORT=${DB_PORT:-3306}
DB_NAME=${DB_NAME:-appdb}
EOF
chmod 600 /etc/app.env

# ---------------------------------------------------------------------------
# 6. Initialise the database schema
# ---------------------------------------------------------------------------
set -a; source /etc/app.env; set +a
cd "$APP_DIR"
"$APP_DIR/venv/bin/python" - <<'PYEOF'
from app import app, db
with app.app_context():
    db.create_all()
    print("Database tables created.")
PYEOF

# ---------------------------------------------------------------------------
# 7. systemd service
# ---------------------------------------------------------------------------
cat > /etc/systemd/system/flask-app.service <<EOF
[Unit]
Description=Flask Inventory App
After=network.target

[Service]
User=$APP_USER
WorkingDirectory=$APP_DIR
EnvironmentFile=/etc/app.env
ExecStart=$APP_DIR/venv/bin/gunicorn \
    --workers 3 \
    --bind 0.0.0.0:5000 \
    --access-logfile /var/log/flask-app-access.log \
    --error-logfile /var/log/flask-app-error.log \
    app:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable flask-app
systemctl start flask-app

echo "Setup complete. Flask app running on port 5000."
