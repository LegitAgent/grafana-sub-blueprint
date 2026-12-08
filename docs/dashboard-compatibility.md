# Dashboard capabilities and dependencies

Generic dashboard definitions are maintained in dashboards/. Edit in Grafana, export JSON, and replace the corresponding file before redeploying. Organization-specific input files are intentionally excluded from this repository.

Blocked panels show requirements, not fabricated values. AWS connections are not configured.

| Dashboard file | AWS dependencies |
| --- | --- |
| application-overview.json | Yes |
| application-hub.json | No |
| cost.json | Yes |
| cost-cloudwatch.json | Yes |
| infrastructure.json | Yes |
| application-logs.json | Yes |
| application-usage.json | Yes |

## Important distinctions

- Application HTTP counters and histograms measure requests that reach Java, not edge/ALB rejection traffic.
- Java CPU and JVM-managed memory are not container RSS, Pod readiness, or node measurements.
- Unique-client, device/browser, full-path, response-byte, and request-detail analytics need richer request telemetry.
- CloudWatch estimated charges are account/service month-to-date values, not tagged application costs.
- Application cost allocation requires AWS billing data, appropriate tags, and an agreed accounting model.
- These normal dashboard links use Grafana login; public sharing is not enabled.

Kubernetes replica/availability replacements use kube-state-metrics. They are
explicit local equivalents, not measurements of ALB targets or ECS tasks.
Elasticsearch restart/replica panels describe Kubernetes state, not log indexing health.
No missing series is silently converted to a healthy zero.

Reference: https://github.com/kubernetes/kube-state-metrics/tree/main/docs/metrics/workload

Container CPU/memory panels now use kubelet/cAdvisor: CPU in cores and memory
working-set bytes. These are separate from JVM heap and do not measure Aurora
capacity, database connections, or database freeable memory.

## Per-panel requirements

### application-overview.json

| Panel | Status | Requirement |
| --- | --- | --- |
|  | layout | Original section/header retained. |
| KPIs | layout | Original section/header retained. |
| Available Java replicas | adapted | Kubernetes available replicas for hello-world-app. This replaces AWS target health; it does not probe HTTP or represent ALB targets. |
| Unavailable Java replicas | adapted | Kubernetes unavailable replicas, not ALB unhealthy targets. Missing scrape data stays No data. |
| Java deployment down | adapted | 1 when desired replicas are positive and available replicas are zero; 0 otherwise. A deployment intentionally scaled to zero is not marked down. Missing metrics stay No data. |
| Application requests (selected range) | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Application HTTP 4xx responses | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Application HTTP 5xx responses | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Desired and available Java replicas | adapted | Kubernetes replica counts replacing ECS task counts. Availability does not prove an HTTP request succeeds. |
| [AWS REQUIRED] DB CONNECTIONS | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/RDS: DatabaseConnections. Local PostgreSQL is deployed, but database connections, CPU, memory, and I/O require a PostgreSQL exporter and/or container metrics; kube-state-metrics does not supply these measurements. |
| Error rate | layout | Original section/header retained. |
| ERROR RATE | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Application HTTP 4xx/5xx responses | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Application requests (selected range) | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Error rate trend | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Traffic, latency & health | layout | Original section/header retained. |
| Application requests per minute | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Application response duration | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Java replica availability | adapted | Kubernetes deployment availability over time, replacing ALB target health. Not an ingress health probe. |
| Cost (us-east-1 billing metrics) | layout | Original section/header retained. |
| [AWS REQUIRED] Total estimated charges | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Billing: EstimatedCharges. EstimatedCharges is cumulative account/service month-to-date billing, published in us-east-1 for worldwide charges after billing alerts are enabled. It is not per-application attribution or daily spend. Use CUR/Athena with activated allocation tags for application cost breakdowns. |
| [AWS REQUIRED] Daily cost by service | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Billing: EstimatedCharges. EstimatedCharges is cumulative account/service month-to-date billing, published in us-east-1 for worldwide charges after billing alerts are enabled. It is not per-application attribution or daily spend. Use CUR/Athena with activated allocation tags for application cost breakdowns. |
| Logs | layout | Original section/header retained. |
| Application log volume | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. |
| Application logs | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. |
| Recent errors (status >= 400) | layout | Original section/header retained. |
| [TELEMETRY REQUIRED] Recent error requests | instrumentation-required | Requires structured request records containing method, path, response status, duration, and optional client/user-agent fields. Current JUL messages do not contain that complete schema. Error severity logs cannot substitute for HTTP error requests. |
| Compute & data stores | layout | Original section/header retained. |
| Java container CPU and memory | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. |
| PostgreSQL container CPU and memory | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. PostgreSQL replaces the database compute view; connections, query latency, and Aurora capacity still need separate telemetry. |
| [AWS REQUIRED] Redis CPU & memory (ECS container) | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/ECS: CPUUtilization, MemoryUtilization. OTel Java application telemetry does not measure this AWS resource. |
| Storage | layout | Original section/header retained. |
| [AWS REQUIRED] S3 bucket size | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/S3: BucketSizeBytes. OTel Java application telemetry does not measure this AWS resource. |
| [AWS REQUIRED] S3 object count | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/S3: NumberOfObjects. OTel Java application telemetry does not measure this AWS resource. |
| RDS | layout | Original section/header retained. |
| PostgreSQL container CPU usage | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. PostgreSQL replaces the database compute view; connections, query latency, and Aurora capacity still need separate telemetry. |
| PostgreSQL container memory working set | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. PostgreSQL replaces the database compute view; connections, query latency, and Aurora capacity still need separate telemetry. |
| [AWS REQUIRED] RDS connections | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/RDS: DatabaseConnections. Local PostgreSQL is deployed, but database connections, CPU, memory, and I/O require a PostgreSQL exporter and/or container metrics; kube-state-metrics does not supply these measurements. |

### application-hub.json

| Panel | Status | Requirement |
| --- | --- | --- |
| Application Observability | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |
| Overview | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |
| Application Usage | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |
| Application Logs | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |
| Infrastructure & Platform Health | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |
| AWS Cost | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |
| Request traces | adapted | Navigation uses stable generated UIDs; no hardcoded external CSV or original application URLs. |

### cost.json

| Panel | Status | Requirement |
| --- | --- | --- |
| About this dashboard | layout | Original section/header retained. |
| [AWS REQUIRED] Month-to-date cost | aws-required | Requires the Grafana Athena plugin, an authenticated AWS role, an Athena workgroup/results bucket, a CUR table in Glue/Athena, account_id, cur_db, cur_table, and activated application/project cost tags. The supplied SQL is an unblended usage-cost view, not a complete invoice or an amortized net-cost view. The forecast is simple linear extrapolation, not AWS Cost Explorer forecasting. |
| [AWS REQUIRED] Forecast (MTD/day x days) | aws-required | Requires the Grafana Athena plugin, an authenticated AWS role, an Athena workgroup/results bucket, a CUR table in Glue/Athena, account_id, cur_db, cur_table, and activated application/project cost tags. The supplied SQL is an unblended usage-cost view, not a complete invoice or an amortized net-cost view. The forecast is simple linear extrapolation, not AWS Cost Explorer forecasting. |
| [AWS REQUIRED] Daily cost by service (top 10) | aws-required | Requires the Grafana Athena plugin, an authenticated AWS role, an Athena workgroup/results bucket, a CUR table in Glue/Athena, account_id, cur_db, cur_table, and activated application/project cost tags. The supplied SQL is an unblended usage-cost view, not a complete invoice or an amortized net-cost view. The forecast is simple linear extrapolation, not AWS Cost Explorer forecasting. |
| [AWS REQUIRED] Cost by service (period) | aws-required | Requires the Grafana Athena plugin, an authenticated AWS role, an Athena workgroup/results bucket, a CUR table in Glue/Athena, account_id, cur_db, cur_table, and activated application/project cost tags. The supplied SQL is an unblended usage-cost view, not a complete invoice or an amortized net-cost view. The forecast is simple linear extrapolation, not AWS Cost Explorer forecasting. |
| [AWS REQUIRED] Cost by application tag | aws-required | Requires the Grafana Athena plugin, an authenticated AWS role, an Athena workgroup/results bucket, a CUR table in Glue/Athena, account_id, cur_db, cur_table, and activated application/project cost tags. The supplied SQL is an unblended usage-cost view, not a complete invoice or an amortized net-cost view. The forecast is simple linear extrapolation, not AWS Cost Explorer forecasting. |
| [AWS REQUIRED] Top 20 resources by cost | aws-required | Requires the Grafana Athena plugin, an authenticated AWS role, an Athena workgroup/results bucket, a CUR table in Glue/Athena, account_id, cur_db, cur_table, and activated application/project cost tags. The supplied SQL is an unblended usage-cost view, not a complete invoice or an amortized net-cost view. The forecast is simple linear extrapolation, not AWS Cost Explorer forecasting. |

### cost-cloudwatch.json

| Panel | Status | Requirement |
| --- | --- | --- |
|  | layout | Original section/header retained. |
| Cost by service | layout | Original section/header retained. |
| [AWS REQUIRED] Total estimated charges | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Billing: EstimatedCharges. EstimatedCharges is cumulative account/service month-to-date billing, published in us-east-1 for worldwide charges after billing alerts are enabled. It is not per-application attribution or daily spend. Use CUR/Athena with activated allocation tags for application cost breakdowns. |
| [AWS REQUIRED] Top services | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Billing: EstimatedCharges. EstimatedCharges is cumulative account/service month-to-date billing, published in us-east-1 for worldwide charges after billing alerts are enabled. It is not per-application attribution or daily spend. Use CUR/Athena with activated allocation tags for application cost breakdowns. |
| [AWS REQUIRED] Service charges | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Billing: EstimatedCharges. EstimatedCharges is cumulative account/service month-to-date billing, published in us-east-1 for worldwide charges after billing alerts are enabled. It is not per-application attribution or daily spend. Use CUR/Athena with activated allocation tags for application cost breakdowns. |

### infrastructure.json

| Panel | Status | Requirement |
| --- | --- | --- |
| Kubernetes application workloads | layout | Original section/header retained. |
| Java container CPU and memory | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. |
| Java desired and available replicas | adapted | Kubernetes deployment replicas replacing ECS desired/running tasks. |
| Elasticsearch container CPU and memory | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. Elasticsearch is the local log backend; no Loki workload is measured. |
| Application traffic and Kubernetes availability | layout | Original section/header retained. |
| Application requests per minute | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Application response duration | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Java replica availability | adapted | Kubernetes deployment availability replacing ALB target health. Does not measure requests rejected at ingress. |
| [AWS REQUIRED] ELB 5xx & rejected connections | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/ApplicationELB: HTTPCode_ELB_5XX_Count, RejectedConnectionCount. OTel Java application telemetry does not measure this AWS resource. |
| PostgreSQL (remaining AWS-specific panels marked) | layout | Original section/header retained. |
| PostgreSQL container CPU and memory | adapted | Actual kubelet/cAdvisor container measurements, grouped by node and Pod. CPU is cores used (not percent or Aurora ACUs); memory is working-set bytes (not JVM heap or database freeable memory). Missing data stays No data. PostgreSQL replaces the database compute view; connections, query latency, and Aurora capacity still need separate telemetry. |
| [AWS REQUIRED] Capacity & connections | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/RDS: DatabaseConnections, ServerlessDatabaseCapacity. Local PostgreSQL is deployed, but database connections, CPU, memory, and I/O require a PostgreSQL exporter and/or container metrics; kube-state-metrics does not supply these measurements. |
| [AWS REQUIRED] Latency & storage | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/RDS: FreeableMemory, ReadLatency, VolumeBytesUsed, WriteLatency. Local PostgreSQL is deployed, but database connections, CPU, memory, and I/O require a PostgreSQL exporter and/or container metrics; kube-state-metrics does not supply these measurements. |
| [AWS REQUIRED] ACU used / free | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/RDS: ServerlessDatabaseCapacity. Local PostgreSQL is deployed, but database connections, CPU, memory, and I/O require a PostgreSQL exporter and/or container metrics; kube-state-metrics does not supply these measurements. |
| Redis (ECS container:redis-service) | layout | Original section/header retained. |
| [AWS REQUIRED] CPU & memory | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/ECS: CPUUtilization, MemoryUtilization. OTel Java application telemetry does not measure this AWS resource. |
| [AWS REQUIRED] Cache hit rate | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for Custom/Redis: CacheHitRate. These are custom Redis metrics; no Redis or corresponding exporter is deployed. |
| [AWS REQUIRED] Connections & evictions | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for Custom/Redis: ConnectedClients, EvictedKeys. These are custom Redis metrics; no Redis or corresponding exporter is deployed. |
| Network | layout | Original section/header retained. |
| [AWS REQUIRED] NAT gateway traffic | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/NATGateway: BytesInFromDestination, BytesOutToDestination. OTel Java application telemetry does not measure this AWS resource. |
| [AWS REQUIRED] NAT connections & port errors | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/NATGateway: ActiveConnectionCount, ErrorPortAllocation. OTel Java application telemetry does not measure this AWS resource. |
| Storage | layout | Original section/header retained. |
| [AWS REQUIRED] Bucket size | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/S3: BucketSizeBytes. OTel Java application telemetry does not measure this AWS resource. |
| [AWS REQUIRED] Object count | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/S3: NumberOfObjects. OTel Java application telemetry does not measure this AWS resource. |
| Observability platform health | layout | Original section/header retained. |
| [AWS REQUIRED] Kinesis stream | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Kinesis: GetRecords.IteratorAgeMilliseconds, IncomingBytes, IncomingRecords, WriteProvisionedThroughputExceeded. The lab uses direct OTLP ingestion; it has no Kinesis stream or Lambda forwarder. |
| [AWS REQUIRED] Forwarder Lambda | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Lambda: Duration, Errors, Invocations, Throttles. The lab uses direct OTLP ingestion; it has no Kinesis stream or Lambda forwarder. |
| Elasticsearch desired and available replicas | adapted | The local log backend is Elasticsearch, not Loki. Shows its Kubernetes replicas, not Elasticsearch cluster or indexing health. |
| Elasticsearch container restarts | adapted | Lifetime restart count for each currently exported Elasticsearch container. Resets on Pod replacement. This replaces the Loki liveness placeholder; it is not a log query or an Elasticsearch API health check. |

### application-logs.json

| Panel | Status | Requirement |
| --- | --- | --- |
| Log records (selected range) | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. Stat sums time buckets across the selected range, not records per minute. |
| [PARTIAL] Log volume by application instance | partial | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. Groups the top 10 service.instance.id values instead of AWS log groups, which do not exist in the lab. |
| Error records | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. WARN is severity_number 13-16; ERROR/FATAL is 17+. HTTP 4xx/5xx do not automatically create error-level logs. |
| Warning records | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. WARN is severity_number 13-16; ERROR/FATAL is 17+. HTTP 4xx/5xx do not automatically create error-level logs. |
| Recent error messages | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. WARN is severity_number 13-16; ERROR/FATAL is 17+. HTTP 4xx/5xx do not automatically create error-level logs. |
| Recent application messages | adapted | Elasticsearch records filtered to hello-world-app. Counts are log records, not requests or bytes. Messages are limited to 500; refresh is polling, not streaming. |
| [AWS REQUIRED] Log pipeline lag | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/Kinesis, AWS/Lambda: Duration, GetRecords.IteratorAgeMilliseconds. The lab uses direct OTLP ingestion; it has no Kinesis stream or Lambda forwarder. |

### application-usage.json

| Panel | Status | Requirement |
| --- | --- | --- |
| Users | layout | Original section/header retained. |
| [TELEMETRY REQUIRED] Unique users (period) | instrumentation-required | The source estimates users from distinct client IPs. The current Java request logs/metrics do not store a queryable client identity per request. Add structured request logs with an approved client/session identifier; IP counts are not authenticated user counts and are distorted by proxies/NAT. |
| Application requests (selected range) | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Error rate % | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| p95 latency | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| [TELEMETRY REQUIRED] Unique users per hour | instrumentation-required | The source estimates users from distinct client IPs. The current Java request logs/metrics do not store a queryable client identity per request. Add structured request logs with an approved client/session identifier; IP counts are not authenticated user counts and are distorted by proxies/NAT. |
| Application requests per minute | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| [TELEMETRY REQUIRED] Unique users per day (30d) | instrumentation-required | The source estimates users from distinct client IPs. The current Java request logs/metrics do not store a queryable client identity per request. Add structured request logs with an approved client/session identifier; IP counts are not authenticated user counts and are distorted by proxies/NAT. |
| Traffic | layout | Original section/header retained. |
| [TELEMETRY REQUIRED] Top 20 pages | instrumentation-required | The source groups full request paths and distinct client IPs. The current metric http_route is the HttpServer context '/' even for /hello-world, not a distinct URL path. Add structured request logs with url.path and client identity before calculating these rankings. |
| [TELEMETRY REQUIRED] Top API/search endpoints | instrumentation-required | The source groups full request paths and distinct client IPs. The current metric http_route is the HttpServer context '/' even for /hello-world, not a distinct URL path. Add structured request logs with url.path and client identity before calculating these rankings. |
| Application requests/min by status class | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| Latency p50/p95/p99 | adapted | Application-side OpenTelemetry HTTP measurements, summed across instances of hello-world-app. This is not ALB traffic and excludes requests rejected before reaching the Java server. Prometheus increase/rate extrapolate sampled counters. With no requests, latency and error-rate can be undefined. |
| [TELEMETRY REQUIRED] Device / browser | instrumentation-required | Requires a queryable user-agent on each request. The current application logs contain method and path in message text, not structured user-agent fields. Browser/device classification is not yet collected. |
| [TELEMETRY REQUIRED] Bytes sent | instrumentation-required | Requires per-response body/network byte telemetry. The available duration histogram has no byte count. Add an instrumented byte counter or structured response-size logs; record counts are not bytes. |
| Edge & security | layout | Original section/header retained. |
| [AWS REQUIRED] WAF allowed vs blocked | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/WAFV2: AllowedRequests, BlockedRequests. OTel Java application telemetry does not measure this AWS resource. |
| [AWS REQUIRED] ALB connections | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/ApplicationELB: ActiveConnectionCount, NewConnectionCount. OTel Java application telemetry does not measure this AWS resource. |
| [AWS REQUIRED] ALB & target errors | aws-required | Requires AWS CloudWatch access and matching deployed resources/dimensions for AWS/ApplicationELB: HTTPCode_ELB_5XX_Count, HTTPCode_Target_4XX_Count, HTTPCode_Target_5XX_Count. OTel Java application telemetry does not measure this AWS resource. |
| Request log | layout | Original section/header retained. |
| [TELEMETRY REQUIRED] Recent requests | instrumentation-required | Requires structured request records containing method, path, response status, duration, and optional client/user-agent fields. Current JUL messages do not contain that complete schema. Error severity logs cannot substitute for HTTP error requests. |
