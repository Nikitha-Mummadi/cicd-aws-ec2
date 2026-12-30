#!/usr/bin/env bash
set -euo pipefail
RELEASE="$1"
DIR="/opt/app/releases/$RELEASE"
PREVIOUS=$(readlink -f /opt/app/current)

activate() {
  ln -sfn "$1" /opt/app/current
  sudo systemctl reset-failed cicd-app || true
  sudo systemctl restart cicd-app || true
}

healthy() {
  for i in $(seq 1 15); do
    if curl -fs http://localhost:8000/health; then return 0; fi
    sleep 2
  done
  return 1
}

mkdir -p "$DIR"
tar -xzf "/tmp/$RELEASE.tar.gz" -C "$DIR"
cd "$DIR"
python3.12 -m venv .venv
.venv/bin/pip install -r requirements.txt
echo "APP_VERSION=$RELEASE" > release.env

activate "$DIR"
if healthy; then
  echo "Deployed $RELEASE"
  exit 0
fi

echo "$RELEASE is unhealthy. Rolling back to $PREVIOUS"
START=$(date +%s)
activate "$PREVIOUS"
if healthy; then
  echo "Rollback succeeded in $(( $(date +%s) - START ))s"
else
  echo "Rollback FAILED. Manual action needed"
fi
exit 1