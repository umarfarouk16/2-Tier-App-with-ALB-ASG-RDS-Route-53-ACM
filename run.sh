#!/bin/bash
# Reads DB credentials from environment variables (set by user-data.sh)
# and starts the app with Gunicorn.

set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
VENV="$APP_DIR/.venv"

cd "$APP_DIR"

# Create venv if it doesn't exist
if [ ! -d "$VENV" ]; then
    python3 -m venv "$VENV"
fi

"$VENV/bin/pip" install --quiet --upgrade pip
"$VENV/bin/pip" install --quiet -r requirements.txt

# Initialise DB tables
"$VENV/bin/python" - <<'EOF'
from app import app, db
with app.app_context():
    db.create_all()
    print("DB tables ready.")
EOF

# Start Gunicorn
exec "$VENV/bin/gunicorn" \
    --workers 3 \
    --bind 0.0.0.0:8000 \
    --access-logfile /home/ubuntu/access.log \
    --error-logfile /home/ubuntu/error.log \
    app:app
