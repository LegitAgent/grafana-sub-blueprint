# Application dashboard maintenance

Open the [application hub](http://grafana.localhost:9091/d/application-hub-hello-world-app) in the Observability Lab folder.

| Dashboard | UID |
| --- | --- |
| Application hub | application-hub-hello-world-app |
| Application overview | application-overview-hello-world-app |
| Application usage | hello-world-app-usage |
| Application logs | hello-world-app-logs |
| Infrastructure | hello-world-app-infra |
| Kubernetes modeled allocation costs | kubecost-local-allocation |
| AWS CUR cost requirements | shared-cost |
| AWS account billing requirements | aws-account-cost-cloudwatch |

## Edit, export, and redeploy

1. Edit and save the dashboard in Grafana.
2. Export its JSON.
3. Replace the matching file in dashboards/, keeping the dashboard UID and existing data-source UIDs.
4. Rebuild/import the Grafana image and restart Grafana using the established image-update workflow.

The existing file provider allows UI edits, but UI edits do not update repository files. A later provisioning update can overwrite UI changes. No dashboard-generation script is required.

Data source UIDs remain cg3spvirq72tcb (Prometheus), fg3w309yhcohsa (Elasticsearch), dg3vnda5rti4gc (Jaeger), and kubecost-allocation (Infinity/Kubecost).

## Data requirements

See [dashboard-compatibility.md](dashboard-compatibility.md) for each panel. Unused AWS infrastructure panels and duplicate local panels have been removed. Dedicated AWS billing views still need AWS data and permissions. Local CPU/memory panels use cAdvisor; replica/readiness panels use kube-state-metrics. User/device/path/response-byte analytics and PostgreSQL query/connection statistics still need additional instrumentation. Kubecost allocations are modeled costs rather than AWS invoices. Public sharing is not enabled.

## Repository privacy

Use generic application names, sample data, and placeholder resource identifiers in this repository. Private reference dashboards and organization-specific AWS resource configuration stay outside version control and outside container build contexts. Do not put credentials in exported JSON. Review dashboard titles, queries, descriptions, links, tags, data-source settings, and filenames before committing or sharing.

Original private reference files were retained outside this repository. This cleanup does not rewrite Git history or publish changes.

## Validation

The migrated queries were checked against the local backends: HTTP counters/histograms and Java runtime metrics in Prometheus; service/severity/time-bucket/instance queries in Elasticsearch; and service-based Jaeger trace searches. File provisioning and deployed file checksums were verified. Grafana's existing login was retained.
