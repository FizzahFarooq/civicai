#!/bin/bash
# Usage: set-receiver.sh someone@example.com
# Writes the alert receiver into alertmanager.yml and reloads Alertmanager.
set -euo pipefail
DIR="${AM_DIR:-/opt/monitoring/alertmanager}"
TO="${1:?give an email address}"
[[ "$TO" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+$ ]] || { echo "Bad email: $TO" >&2; exit 1; }
sed "s|__ALERT_TO__|$TO|" "$DIR/alertmanager.yml.tmpl" > "$DIR/alertmanager.yml"
curl -fsS --retry 5 --retry-connrefused -X POST "${AM_URL:-http://localhost:9093}/-/reload"
echo "Alerts now go to: $TO"
