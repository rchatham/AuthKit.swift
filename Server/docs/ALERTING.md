# AuthKit Server Alerting Guide

This guide covers setting up monitoring and alerting for the AuthKit authentication server.

## Overview

AuthKit exposes Prometheus-compatible metrics at `/metrics`, enabling integration with standard monitoring stacks:

- **Prometheus** - Metrics collection and alerting
- **Alertmanager** - Alert routing and notifications
- **Grafana** - Visualization dashboards

## Quick Start

### 1. Configure Prometheus to Scrape AuthKit

Add to your `prometheus.yml`:

```yaml
scrape_configs:
  - job_name: 'authkit'
    static_configs:
      - targets: ['authkit.example.com:8080']
    metrics_path: '/metrics'
    scheme: 'https'
    tls_config:
      insecure_skip_verify: false
```

For multiple environments:

```yaml
scrape_configs:
  - job_name: 'authkit-production'
    static_configs:
      - targets: ['api.example.com']
    metrics_path: '/metrics'
    scheme: 'https'
    relabel_configs:
      - target_label: environment
        replacement: production

  - job_name: 'authkit-staging'
    static_configs:
      - targets: ['staging-api.example.com']
    metrics_path: '/metrics'
    scheme: 'https'
    relabel_configs:
      - target_label: environment
        replacement: staging
```

### 2. Import Alert Rules

Copy `monitoring/alerts.yaml` to your Prometheus rules directory:

```bash
cp monitoring/alerts.yaml /etc/prometheus/rules/authkit-alerts.yaml
```

Add to `prometheus.yml`:

```yaml
rule_files:
  - "rules/authkit-alerts.yaml"
```

Reload Prometheus:

```bash
curl -X POST http://localhost:9090/-/reload
```

### 3. Configure Alertmanager

Example `alertmanager.yml` for Slack notifications:

```yaml
global:
  slack_api_url: 'https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK'

route:
  receiver: 'slack-notifications'
  group_by: ['alertname', 'service']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  routes:
    - match:
        severity: critical
      receiver: 'slack-critical'
      continue: true
    - match:
        severity: warning
      receiver: 'slack-warnings'

receivers:
  - name: 'slack-notifications'
    slack_configs:
      - channel: '#alerts'
        send_resolved: true

  - name: 'slack-critical'
    slack_configs:
      - channel: '#critical-alerts'
        send_resolved: true
        title: '{{ .Status | toUpper }}: {{ .CommonAnnotations.summary }}'
        text: '{{ .CommonAnnotations.description }}'

  - name: 'slack-warnings'
    slack_configs:
      - channel: '#warnings'
        send_resolved: true
```

## Available Metrics

### Request Metrics

| Metric | Type | Description |
|--------|------|-------------|
| `authkit_requests_total` | Counter | Total requests by endpoint and status |
| `authkit_request_duration_seconds` | Histogram | Request latency distribution |

**Labels:**
- `endpoint` - API endpoint (e.g., `/auth/login`)
- `status` - HTTP status code

### Authentication Metrics

| Metric | Type | Description |
|--------|------|-------------|
| `authkit_logins_total` | Counter | Login attempts by result |
| `authkit_registrations_total` | Counter | User registrations |
| `authkit_token_refreshes_total` | Counter | Token refresh operations |
| `authkit_password_resets_total` | Counter | Password reset requests |

**Labels:**
- `result` - `success` or `failure`

### Security Metrics

| Metric | Type | Description |
|--------|------|-------------|
| `authkit_rate_limit_hits_total` | Counter | Rate limit violations |
| `authkit_account_lockouts_total` | Counter | Account lockouts |
| `authkit_token_blacklist_size` | Gauge | Revoked tokens count |

### Health Metrics

| Metric | Type | Description |
|--------|------|-------------|
| `authkit_info` | Gauge | Server version info |
| `authkit_uptime_seconds` | Gauge | Server uptime |
| `authkit_active_sessions` | Gauge | Active session count |

## Alert Categories

### Critical Alerts

These require immediate attention:

| Alert | Condition | Action |
|-------|-----------|--------|
| `AuthKitServerDown` | Server unreachable | Check server health, restart if needed |
| `AuthKitHighErrorRate` | >5% 5xx errors | Check logs, database connectivity |
| `AuthKitDatabaseDown` | DB connection failed | Verify database, check credentials |

### Warning Alerts

These require investigation:

| Alert | Condition | Action |
|-------|-----------|--------|
| `AuthKitRedisDown` | Redis unavailable | Check Redis, verify fallback working |
| `AuthKitHighLoginFailureRate` | >30% login failures | Check for attacks, credential issues |
| `AuthKitAccountLockoutSpike` | High lockout rate | Investigate source IPs |
| `AuthKitRateLimitSpike` | High rate limit hits | Check for abuse, adjust limits |
| `AuthKitSlowResponses` | P95 latency >1s | Profile endpoints, check database |

### Info Alerts

These are for awareness:

| Alert | Condition | Action |
|-------|-----------|--------|
| `AuthKitCertificateExpiringSoon` | SSL expires <14 days | Renew certificate |
| `AuthKitTokenBlacklistGrowing` | Rapid blacklist growth | Monitor, may be expected |
| `AuthKitNoTraffic` | No requests for 15m | Verify routing, may be expected |

## Grafana Dashboard

Import the Grafana dashboard for visual monitoring:

1. Go to Grafana → Dashboards → Import
2. Upload `monitoring/grafana-dashboard.json` or paste dashboard JSON
3. Select your Prometheus data source

### Key Panels

- **Request Rate** - Requests per second by endpoint
- **Error Rate** - 4xx and 5xx errors over time
- **Latency Percentiles** - P50, P95, P99 response times
- **Login Success Rate** - Authentication success/failure ratio
- **Active Sessions** - Current session count
- **Rate Limit Hits** - Blocked requests over time

## Runbooks

### AuthKit Server Down

**Symptoms:** No response from `/health` endpoint

**Steps:**
1. Check if container is running: `docker ps | grep authkit`
2. Check container logs: `docker logs authkit-production --tail 100`
3. Check system resources: `htop`, `df -h`
4. Restart if needed: `docker restart authkit-production`
5. Verify health: `curl https://api.example.com/health`

### High Error Rate

**Symptoms:** >5% of requests returning 5xx

**Steps:**
1. Check application logs for stack traces
2. Verify database connectivity
3. Check Redis connectivity
4. Look for recent deployments
5. Check resource utilization (CPU, memory)
6. Consider rolling back recent changes

### Database Down

**Symptoms:** Health check shows database unhealthy

**Steps:**
1. Check database status: `doctl databases list`
2. Verify connection string in 1Password
3. Check database firewall rules
4. Test direct connection: `psql $DATABASE_URL`
5. Contact DigitalOcean support if managed DB

### Redis Down

**Symptoms:** Rate limiting falls back to database

**Steps:**
1. Check Redis status: `doctl databases list | grep redis`
2. Test Redis connection: `redis-cli -u $REDIS_URL ping`
3. Check Redis memory usage
4. Server will function (degraded) without Redis

### High Login Failure Rate

**Symptoms:** >30% of logins failing

**Steps:**
1. Check if specific IPs are causing failures
2. Look for brute-force patterns in logs
3. Verify no credential database issues
4. Consider temporary IP blocks for attackers
5. Review rate limiting configuration

### Certificate Expiring

**Symptoms:** SSL certificate expires in <14 days

**Steps:**
1. SSH to server: `make do-ssh ENV=production`
2. Run Certbot renewal: `certbot renew`
3. Reload Nginx: `systemctl reload nginx`
4. Verify: `curl -I https://api.example.com/health`

## Security Considerations

### Protecting the Metrics Endpoint

The `/metrics` endpoint can expose sensitive operational data. Options:

1. **IP Allowlist** (recommended for internal monitoring):
   ```
   METRICS_ALLOWED_IPS=10.0.0.0/8,192.168.0.0/16
   ```

2. **Admin Authentication** (default if no IP allowlist):
   Requires valid admin JWT token

3. **Network Isolation**:
   Only expose metrics on internal network

### What NOT to Alert On

Avoid alert fatigue by not alerting on:

- Individual 4xx errors (expected user errors)
- Normal traffic fluctuations
- Brief spikes in latency (<30s)
- Expected maintenance windows

## Tuning Alerts

Adjust thresholds based on your traffic patterns:

```yaml
# For high-traffic sites, allow more errors
- alert: AuthKitHighErrorRate
  expr: ... > 0.01  # 1% instead of 5%

# For low-traffic sites, extend evaluation windows
- alert: AuthKitNoTraffic
  for: 1h  # Instead of 15m
```

## Troubleshooting

### No Metrics Appearing

1. Verify AuthKit is running: `curl /health`
2. Check metrics endpoint: `curl /metrics`
3. Verify Prometheus target: `http://prometheus:9090/targets`
4. Check firewall allows Prometheus scraping

### Alerts Not Firing

1. Verify rules are loaded: `http://prometheus:9090/rules`
2. Check Alertmanager config: `amtool check-config alertmanager.yml`
3. Test alert routing: `amtool config routes test --tree`

### False Positives

1. Increase `for` duration to require longer condition
2. Add more specific label matching
3. Consider time-of-day inhibitions for maintenance windows
