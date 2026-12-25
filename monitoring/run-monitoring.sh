#!/bin/bash
# Run on the MASTER after filling in the config files in /opt/monitoring
set -euo pipefail
M=/opt/monitoring
docker run -d --name prometheus --restart unless-stopped -p 9090:9090 \
  -v $M/prometheus:/etc/prometheus:ro -v prometheus-data:/prometheus prom/prometheus
docker run -d --name alertmanager --restart unless-stopped -p 9093:9093 \
  -v $M/alertmanager:/etc/alertmanager:ro prom/alertmanager
docker run -d --name blackbox --restart unless-stopped -p 9115:9115 prom/blackbox-exporter
docker run -d --name grafana --restart unless-stopped -p 3000:3000 \
  -v grafana-data:/var/lib/grafana grafana/grafana
