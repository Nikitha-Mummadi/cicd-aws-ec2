#!/usr/bin/env bash
set -euo pipefail
RELEASE="$1"
DIR="/opt/app/releases/$RELEASE"

mkdir -p "$DIR"
tar -xzf "/tmp/$RELEASE.tar.gz" -C "$DIR"
cd "$DIR"
python3.12 -m venv .venv
.venv/bin/pip install -r requirements.txt
echo "APP_VERSION=$RELEASE" > release.env

ln -sfn "$DIR" /opt/app/current
sudo systemctl restart cicd-app

for i in $(seq 1 15); do
  if curl -fsS http://localhost:8000/health; then exit 0; fi
  sleep 2
done
echo "Health check failed"
exit 1