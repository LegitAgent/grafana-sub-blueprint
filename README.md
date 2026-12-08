# Local observability lab

A local SRE learning project: a Java 21 HTTP app sends metrics, logs, and traces through OpenTelemetry to Prometheus, Elasticsearch, and Jaeger. Grafana visualizes them. The full stack runs in a single-node Kind Kubernetes cluster on Podman, with Contour ingress and Argo CD GitOps.

**Supported setup:** Windows + Ubuntu WSL2. Run the shell scripts from Ubuntu. They mix Linux tools with Windows `podman.exe`, `kind.exe`, `kubectl.exe`, and `curl.exe`; they are not generic Linux/macOS installers.

## Tools and Uses

| Tool | Role in this lab |
| --- | --- |
| Podman / Podman Desktop | Builds container images and runs the Linux machine containing the Kind node. Desktop provides a GUI for inspection. |
| Compose | Defines the alternative container-only stack and supplies image build definitions to the Kubernetes script. |
| Kind | Runs real Kubernetes inside containerized nodes; creates the cluster and imports image archives. |
| Kubernetes / kubectl | Kubernetes schedules and maintains Pods. kubectl is the client for inspecting resources and applying manifests. |
| Helm | Packages and templates Kubernetes resources. The script installs Contour with Helm; Argo CD renders the observability chart. |
| Argo CD | Reads the chart from Git and synchronizes the application resources into Kubernetes. It does not build images. |
| Ingress / Contour / Envoy | Ingress resources declare hostname/path routes. Contour watches those rules and configures Envoy. Envoy receives and forwards the HTTP/HTTPS requests. |
| OpenTelemetry Java agent | Instruments the Java process and exports its telemetry using OTLP/HTTP. |
| OpenTelemetry Collector | Receives telemetry, exposes metrics for scraping, and exports logs and traces to their backends. |
| Prometheus | Scrapes and stores numeric time-series metrics; supports PromQL queries. |
| Elasticsearch | Stores application log records for searching. |
| Jaeger | Stores and queries request traces and their spans. |
| Grafana | Queries the backends and displays dashboards, logs, and traces. |

## Architecture and pipeline

```mermaid
flowchart LR
    Browser["Browser"] -->|"HTTP :9091 / HTTPS :9443"| Envoy
    Script["kubernetes_setup.sh"] -->|"machine, image builds, archive import"| Kind["Podman + Kind node"]
    Script -->|"Helm install"| Contour
    Script -->|"bootstrap"| Argo
    Git["Git: Helm chart + values"] --> Argo
    subgraph Cluster["Kind cluster: observability-lab"]
        subgraph IngressNS["projectcontour namespace"]
            Contour["Contour controller"]
            Contour -->|"configures"| Envoy["Envoy proxy"]
        end
        subgraph ArgoNS["argocd namespace"]
            Argo["Argo CD"]
        end
        subgraph AppNS["default namespace"]
            App["Java app + OTel agent"] -->|"OTLP/HTTP :4318"| Collector["OTel Collector"]
            Prom["Prometheus"] -->|"scrapes :8889/metrics"| Collector
            Collector -->|"logs / HTTP :9200"| ES["Elasticsearch"]
            Collector -->|"traces / OTLP gRPC :4317"| Jaeger["Jaeger"]
            Grafana["Grafana"] -->|"queries :9090"| Prom
            Grafana -->|"queries :9200"| ES
            Grafana -->|"queries :16686"| Jaeger
        end
        Rules["Ingress rules in default + argocd"] --> Contour
        Argo -->|"renders chart and syncs resources"| AppNS
        Envoy -->|"app.localhost / Service :8000"| App
        Envoy -->|"grafana.localhost / Service :3000"| Grafana
        Envoy -->|"argocd.localhost / HTTPS Service :443"| Argo
    end
```

**Deployment:** the script builds images, creates/reuses Kind, imports images, installs Contour and Argo CD, and creates the Argo CD Application. Argo CD fetches the chart from Git and applies its resources. The script waits for Synced/Healthy and checks all three Windows-facing routes.

**Requests and telemetry:** browser -> Kind host mapping -> Envoy -> application Service -> Pod. A Java request produces telemetry sent to the Collector. Prometheus pulls metrics every 15 seconds; the Collector pushes logs to Elasticsearch and traces to Jaeger. Grafana queries all three.

The application Ingress resources live in `default`; Argo CD's Ingress lives in `argocd`. Contour watches them across namespaces. Namespaces group resources, not nodes: all these Pods share one node. `contour.ingressStatusAddress: 127.0.0.1` reports the local entry address so Argo CD can assess Ingress health; it does not create routing or DNS.

## Download and install prerequisites

| Where | Install / make available |
| --- | --- |
| Windows | [WSL2 + Ubuntu](https://learn.microsoft.com/en-us/windows/wsl/install), [Podman Desktop](https://podman-desktop.io/docs/installation/windows-install), and Windows Podman. Podman 6.2.0+ includes the Windows stale API socket fix. |
| Windows, accessible from WSL | `podman.exe`, [Kind](https://podman-desktop.io/docs/kind/installing-the-kind-cli) (`kind.exe`), [kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-windows/) (`kubectl.exe`), and `curl.exe`. Podman Desktop's CLI tools/Kind extension can help install these. |
| Ubuntu WSL | Bash, Git, Podman client, `podman-compose`, OpenSSL, and [Linux Helm](https://helm.sh/docs/intro/install/). `base64`, `tr`, `grep`, `mktemp`, and `wslpath` must be available. |

In Ubuntu 24.04, install the distribution packages with:

```bash
sudo apt update
sudo apt install -y git podman podman-compose openssl curl ca-certificates
```

Install Helm using its linked official guide. The script expects the Compose provider at `/usr/bin/podman-compose`. No host Java, Go, Docker engine, or Argo CD CLI is required; Java compilation happens inside the image build.

Your Ubuntu user needs access to the Podman machine's shared socket. For the standard rootful Ubuntu/Podman setup, grant membership in GID 10, then exit and reopen the WSL session:

```bash
sudo usermod --append --groups 10 "$(whoami)"
```

See the [official WSL socket-permissions guide](https://podman-desktop.io/docs/podman/accessing-podman-from-another-wsl-instance). The group is normally named `uucp` in Ubuntu. These permissions are a prerequisite, not something the script changes automatically.

## Clone and run

From Ubuntu WSL:

```bash
mkdir -p ~/projects
cd ~/projects
git clone https://github.com/LegitAgent/grafana-sub-blueprint.git
cd grafana-sub-blueprint
bash kubernetes_setup.sh
```

Select an existing **rootful** Podman machine or choose **Create new**. New-machine prompts default to 4 CPUs, 6144 MiB memory, and 50 GiB disk; actual resource handling depends on the WSL/Podman provider. Leave ports `9091` and `9443` free, and stop other lab machines using them before testing a new environment.

The script creates/reuses cluster `observability-lab`, context `kind-observability-lab`, and writes its connection file to `~/.kube/observability-lab.yaml`. It uses `podman save` -> `kind load image-archive`; `kind load docker-image` expects source images in Docker.

**Git is the application source of truth.** `argocd/observability-lab.yaml` currently points to this repository's default branch (`HEAD`) and `helm-charts/observability-lab`. If using a fork, change `repoURL` to your fork. Commit and push chart/value changes before expecting Argo CD to deploy them. An offline or private repository needs additional access configuration.

### Open the applications

| URL | Login / use |
| --- | --- |
| http://app.localhost:9091/hello-world | Refresh to generate requests and telemetry. `/` is also available. |
| http://grafana.localhost:9091 | Fresh database: `admin` / `admin`, then change the password. Existing databases retain their credentials. |
| https://argocd.localhost:9443 | Username `admin`; the script prints the command to retrieve its initial password. |

Argo CD ingress uses a self-signed certificate. The browser warns until you explicitly trust it. The script verifies HTTPS using the generated certificate without changing Windows trust settings. Local certificate/key files are outside Git at `~/.local/share/observability-lab/tls/`; they are reused, valid for one year when generated, and not automatically renewed.

### Inspect and retrieve the initial password

For additional commands in a new WSL terminal, define this helper:

```bash
labkubectl() {
    kubectl.exe \
        --kubeconfig "$(wslpath -w "$HOME/.kube/observability-lab.yaml")" \
        --context kind-observability-lab "$@"
}

labkubectl get pods -A
labkubectl get pvc -n default
labkubectl get application observability-lab -n argocd
```

Get the initial Argo CD password without saving it to a file:

```bash
labkubectl -n argocd get secret argocd-initial-admin-secret \
    -o jsonpath='{.data.password}' | base64 --decode
```

This is the bootstrap password, not necessarily the current password after it has been changed. Use the script's printed command if preferred. When manually pasting Windows UNC paths into Bash, single-quote them so leading backslashes survive.

**Podman Desktop:** Kubernetes -> select `kind-observability-lab` -> Pods/Services; filter `default`, `projectcontour`, or `argocd`. The outer Kind node appears under Containers. No manual browser port-forwarding is required for the three ingress URLs.

### Verify telemetry

Generate app requests, then use Grafana with a recent time range:

- **Metrics:** open the metrics dashboard; export, 15-second scraping, and dashboard refresh are separate intervals.
- **Logs:** Explore -> Elasticsearch -> `body.text:*`.
- **Traces:** Explore -> Jaeger -> Search -> service `hello-world-app`, operation All. Trace IDs identify requests; searching by service avoids hardcoded IDs.

The setup's route checks verify Java's response, Grafana database health, and the Argo CD HTTPS UI. They do not prove every telemetry record reached its backend.

## Ports

All entries are TCP. Internal Services are reachable inside Kubernetes, not directly on Windows.

| Host or internal address | Listener / purpose |
| --- | --- |
| Windows `127.0.0.1:9091` -> node `80` | Envoy HTTP ingress for Java and Grafana, selected by hostname. |
| Windows `127.0.0.1:9443` -> node `443` | Envoy HTTPS ingress for Argo CD. |
| Assigned host API port -> node `6443` | Kubernetes HTTPS API; recorded in kubeconfig, not fixed at `62782`. |
| `hello-world-app:8000` | Java HTTP Service -> Pod `8000`. |
| `grafana:3000` | Grafana UI and query API -> Pod `3000`. |
| `otel-collector:4318` | OTLP/HTTP ingestion of application metrics, logs, and traces. |
| `otel-collector:8889/metrics` | Prometheus-format application metrics endpoint. |
| `prometheus:9090` | Prometheus queries, UI, and self-metrics. |
| `elasticsearch:9200` | HTTP API: Collector writes logs; Grafana queries them. |
| `jaeger:4317` | OTLP/gRPC trace ingestion. |
| `jaeger:16686` | Jaeger UI/query API used by Grafana. |
| Jaeger Pod `4318` / `8888` | Configured alternative OTLP/HTTP ingestion / Jaeger self-metrics; not published by its Service. |
| Envoy Pod `8080` / `8443` | HTTP/HTTPS proxy listeners, reached through node host ports `80` / `443`. |
| `argocd-server:443` (also `:80`) -> Pod `8080` | Argo CD HTTPS UI/API. A Service port is not necessarily the container port. |
| Argo CD Pod `8083` | Server metrics; not the login UI. |

`containerPort` describes the expected listener; the application starts it. `Service.port` is the stable cluster-facing port; `targetPort` is the receiving Pod port. Other Argo CD/Contour components also have internal control/metrics ports installed by their upstream manifests; these are not browser entry points.

## Configuration, persistence, and updates

The observability chart currently requests **five Java replicas** and one replica of each backend. The namespaces are `default` (application), `projectcontour` (ingress infrastructure), and `argocd` (GitOps controller).

| Data | PVC | Request | Container mount |
| --- | --- | --- | --- |
| Metrics | `prometheus-data` | 2Gi | `/prometheus` |
| Grafana database | `grafana-data` | 1Gi | `/var/lib/grafana` |
| Traces | `jaeger-data` | 1Gi | `/var/lib/jaeger` |
| Logs | `elasticsearch-data` | 2Gi | `/usr/share/elasticsearch/data` |
| Application database | `postgresql-data` | 2Gi | `/var/lib/postgresql` |

The `standard` StorageClass uses local-path provisioning. Requests are initial estimates, not enforced disk quotas. PVC-backed data survives Pod replacement; deleting the Kind cluster or its Podman machine loses local storage. Jaeger keeps primary traces for 48 hours and archived traces for 30 days; the archive is not populated automatically. Elasticsearch authentication is disabled for this local lab.

- **Chart/values:** edit, commit, and push. Argo CD auto-syncs and self-heals drift; automatic pruning is disabled. Do not alternate routine direct Helm upgrades with Argo CD management of the same application.
- **ConfigMaps:** supply Collector, Prometheus, and Jaeger settings independently of images. Syncing a mounted file does not guarantee process reload; restart/reload the affected workload when needed.
- **Java/dashboard/image changes:** update the image tag consistently in Compose build definitions, chart values, and the script's `images` array; rebuild and import it into Kind before syncing that Git change. Reusing `:1` does not automatically replace running Pods. Export Grafana UI dashboard edits back into `dashboards/`; provisioning uses fixed data source UIDs.
- **Separate bootstrap resources:** the script manages Contour, Argo CD installation, and Argo CD's ingress. The observability Application does not manage these itself.

Pinned lab versions include Grafana **13.3.2**, Jaeger **2.20.0** (kept for the query-API compatibility tested in this lab), Collector **0.166.0**, Elasticsearch **9.5.6**, Argo CD **3.6.4**, and Contour chart **0.9.0**. Prometheus is pinned to **v3.16.0**. Kind's default node image is still selected by the installed Kind version.

## Application dashboards

Start at the [application hub](http://grafana.localhost:9091/d/application-hub-hello-world-app). Generic dashboard JSON files live in dashboards/. They cover application traffic, HTTP errors, latency, Elasticsearch logs, Java runtime measurements, and Jaeger trace searches.

Panels labeled **AWS REQUIRED**, **TELEMETRY REQUIRED**, or **PARTIAL** describe missing dependencies or changed measurements. See the [maintenance guide](docs/dashboard-integration.md) and [panel dependency report](docs/dashboard-compatibility.md).

Edit dashboards in Grafana, save and export JSON back to dashboards/, then rebuild/redeploy Grafana. Keep dashboard and data-source UIDs stable. UI edits do not automatically update the repo. Public sharing and AWS access are not enabled.

## Alternative: Compose only

After installing the Podman/WSL prerequisites, run `bash local_setup.sh`. This starts the container-only stack from `compose.yaml`, without Kind, Argo CD, or ingress. Use `localhost:8000` for Java, `:3000` for Grafana, `:9090` for Prometheus, `:16686` for Jaeger, and `:9200` for Elasticsearch. Choose this or Kubernetes for normal use rather than running duplicate stacks unnecessarily.

## Startup and troubleshooting

**After a reboot:** start your selected Podman machine and its existing `observability-lab-control-plane` container. Kubernetes restores the deployed workloads; rebuilding is only necessary for image changes. Desktop offers Start under Resources/Containers. From WSL, replace the example machine name:

```bash
machine=observability-fresh-test
(
    cd /mnt/c
    podman.exe machine start "$machine"
)
podman.exe --connection "${machine}-root" start observability-lab-control-plane
```

| Symptom | Check / action |
| --- | --- |
| Missing command | Install the prerequisite in the correct OS; Linux `podman` and Windows `podman.exe` are different clients. |
| Socket permission denied | Check the shared socket's group and your WSL group membership; reopen the session after granting access. |
| WSL cannot translate an Ubuntu UNC working directory | Run Windows machine-init/start operations from `/mnt/c`; the Kubernetes script's `machine_cmd` helper does this. |
| Images absent / Desktop appears empty | Confirm the selected machine and rootful connection. Images in Podman are separate from images imported into Kind. |
| Ingress stays Progressing | Check Contour's `ingressStatusAddress` and the Ingress ADDRESS; reporting an address does not itself prove connectivity. |
| Healthy Pods but empty response/timeouts in the browser | Check host ports, Envoy, and Podman forwarding. Stale netavark rules were encountered when switching test environments. The script fails its HTTP checks rather than clearing firewall rules automatically. |
| Certificate warning | Expected for the local self-signed certificate; always use `https://argocd.localhost:9443`. |
| A temporary forwarded port stops working | Recreate the forwarding session. On a Pod/Deployment, Argo CD uses `8080`; its Service exposes `443`. |

Do not delete machines, remove PVCs, or flush firewall rules as routine troubleshooting. Back up data before destructive cleanup. A separate fresh-test machine preserves the working lab, but stop other machines using the same host ports.

## Repository map and references

`app/`: Java source. Component folders: Containerfiles and configuration. `dashboards/`: exported dashboards. `helm-charts/observability-lab/`: application chart. `argocd/`: Application and UI Ingress. `kind-config.yaml`: node/host mappings. `contour-values.yaml`: ingress infrastructure values. `archive/k8s/`: earlier standalone manifests, not the current deployment source.

[Java agent](https://opentelemetry.io/docs/zero-code/java/agent/getting-started/) · [Collector](https://opentelemetry.io/docs/collector/configuration/) · [Prometheus](https://prometheus.io/docs/prometheus/latest/configuration/configuration/) · [Grafana provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/) · [Jaeger](https://www.jaegertracing.io/docs/2.20/) · [Elasticsearch](https://www.elastic.co/docs/deploy-manage/deploy/self-managed/install-elasticsearch-docker-basic) · [Kind](https://kind.sigs.k8s.io/docs/user/configuration/) · [Contour](https://projectcontour.io/getting-started/) · [Kubernetes storage](https://kubernetes.io/docs/concepts/storage/persistent-volumes/) · [Argo CD automated sync](https://argo-cd.readthedocs.io/en/stable/user-guide/auto_sync/)

## Database and Kubernetes metrics setup

The Kubernetes script prompts for a PostgreSQL password only when the
`postgresql-credentials` Secret does not exist. It preserves existing credentials;
changing a Secret alone does not change an initialized database password.
The chart runs an idempotent schema Job after PostgreSQL is ready and before
Java rolls out. It creates `public.sample_table` without deleting existing rows.
The SQL lives in `helm-charts/observability-lab/files/postgresql-schema.sql`.
Future schema alterations need explicit migrations; `CREATE TABLE IF NOT EXISTS`
does not modify an existing table. Test reads at `/get-notes` (an empty table
returns an empty successful response).

Compose mode also includes PostgreSQL. `local_setup.sh` prompts for its password;
reuse the same password with an existing volume. Its initialization SQL runs only
when PostgreSQL initializes empty storage. PostgreSQL port 5432 stays internal.
The Compose PostgreSQL image embeds the initialization SQL; no host bind mount
is required. Kubernetes uses the official PostgreSQL image plus a ConfigMap/Job.

The pinned kube-state-metrics chart dependency exposes Kubernetes object state at
`kube-state-metrics:8080/metrics`, scraped internally every 15 seconds. No new host
port is opened. Query `kube_pod_container_status_restarts_total` or
`kube_deployment_status_replicas_available` in Grafana's Prometheus Explore view.
This does not yet collect container CPU/memory or add Kubecost, and existing
dashboard placeholder panels have not yet been replaced.

After editing dependencies, run `helm dependency build helm-charts/observability-lab`.
Commit Chart.yaml and Chart.lock with the chart changes. Argo CD reads Git, so
local edits are deployed only after they are pushed. Prometheus restarts when its
chart configuration checksum changes. Jaeger remains pinned at 2.20.0 pending a
separate Grafana query-API compatibility test.

Kubernetes replica/availability and Elasticsearch restart panels now use
kube-state-metrics instead of AWS/Loki placeholders. Grafana image tag `:4`
contains these dashboard definitions; rebuild/import it before pushing the chart
change. Container CPU/memory panels use cAdvisor. Database query/connection statistics,
AWS services, and cost panels still need their respective integrations.

## Container resource metrics

Prometheus discovers Kubernetes nodes and scrapes kubelet's `/metrics/cadvisor`
through the authenticated Kubernetes API-server proxy every 15 seconds (job
`kubernetes-cadvisor`). Its dedicated `prometheus` ServiceAccount uses a projected
token and verifies the API server certificate with the cluster CA. No additional
host ports, container images, or standalone cAdvisor deployment are required.
RBAC permits node discovery and GET on `nodes/proxy`; that proxy permission is
broader than metrics-only access. It is scoped to this dedicated account, not the
default ServiceAccount. This API-proxy approach is for the local lab; for large
clusters, configure direct authenticated kubelet scraping with valid serving
certificates to avoid routing every metrics scrape through the API server.

Only Pod-scoped CPU, memory, and network byte counters are retained to limit series
volume. Discovery automatically includes new nodes; it requires reachable kubelets
and an API server permitted to proxy to them. This is separate from OTel Java/JVM
metrics and kube-state-metrics object-state metrics. Compose does not use this job.
The Prometheus ConfigMap checksum triggers a restart after Argo CD syncs the change.

Verify in Grafana Explore:

```promql
up{job="kubernetes-cadvisor"}
```

CPU usage in cores, by Java Pod (not a percentage of a configured CPU limit):

```promql
sum by (pod) (rate(container_cpu_usage_seconds_total{job="kubernetes-cadvisor",namespace="default",container="hello-world-app"}[5m]))
```

Memory working set in bytes, by Java Pod (not JVM heap alone):

```promql
sum by (pod) (container_memory_working_set_bytes{job="kubernetes-cadvisor",namespace="default",container="hello-world-app"})
```

[Prometheus Kubernetes discovery](https://prometheus.io/docs/prometheus/latest/configuration/configuration/#kubernetes_sd_config)
? [Kubelet authorization](https://kubernetes.io/docs/reference/access-authn-authz/kubelet-authn-authz/)

Grafana image `localhost/grafana-setup-lab:4` includes Java, Elasticsearch, and
PostgreSQL container CPU/memory panels. CPU is measured in cores and memory as
working-set bytes; combined charts use separate axes. Each Pod remains separate.
These replace seven former partial/AWS resource panels. Database connections,
query latency, Aurora ACUs, Redis, billing, and AWS edge/storage panels are not
inferred from container usage and remain explicitly marked.

## Kubecost integration

Kubecost is a separate Helm release in namespace `kubecost`, pinned to chart
3.3.2 using `kubecost-values.yaml`. Reapply those values with the same Helm upgrade
command after changes. Its UI is http://kubecost.localhost:9091. Cloud billing is
not connected: allocation costs are modeled resource costs, not AWS invoices.
The network-cost DaemonSet is enabled; its cloud-topology scheduling restriction
is removed for this single-node Kind lab. Synthetic node labels `local` / `local-a` identify the lab topology for
classification. They are not AWS locations and do not supply AWS billing data.

Grafana image `localhost/grafana-setup-lab:8` bakes Infinity 4.1.8 into
`/opt/grafana-plugins` and provisions data source `kubecost` (UID
`kubecost-allocation`). It uses the internal aggregator HTTP API on port 9004;
no browser port-forward is needed. Select JSON and the backend JQ parser in
Infinity; query `/allocation?window=1h&aggregate=namespace&accumulate=true`.
Use `[.data[] | to_entries[] | .value]` to turn namespace allocations into rows.
Empty results remain empty; do not show them as zero cost. Existing AWS billing
placeholder panels are not replaced with invented allocations.

The setup script now raises the outer Kind node PID limit to 8192, including
reused nodes. This prevents the previously observed 2048-task ceiling; it does
not replace memory sizing or workload resource limits.

Kubecost allocation data is available by namespace once collection/ingestion has
completed. The API can return an empty result during startup or recovery; that
is not evidence of zero cost. The network collector requires node region/zone
labels even locally. Fresh Kind nodes and reused nodes receive explicit `local`
and `local-a` labels; a real EKS deployment must use its actual cloud topology.

The provisioned dashboard `/d/kubecost-local-allocation` displays the last hour's
allocation table by namespace using Infinity's backend JQ parser. Its query was
validated against live namespace allocations. It is separate from AWS Billing/CUR
panels because modeled Kubernetes costs are not account invoices. Grafana image
`:6` contains the plugin, data source, and dashboard. Commit/push the chart only
after building/importing that image into Kind.

Validation on the lab confirmed the Infinity backend returns namespace allocation
rows and the network collector exposes per-Pod egress byte counters. The collector
still emits `CtaLabels` conntrack decoder warnings with this WSL/kernel setup;
those warnings were not suppressed. No real AWS network rates are inferred from
the synthetic local topology labels. Costs remain estimates until pricing and
billing integration are configured.

Grafana image `:7` fixes the Infinity browser query migration by including
`url_options.method: GET` explicitly. API-only tests do not exercise that browser
migration. The plugin installation directory is owned by Grafana UID 472 so
background plugin installation does not fail with permission errors.

Grafana image `:8` removes unused AWS infrastructure cards, obsolete integration
status notes, and duplicate PostgreSQL/request panels from the local dashboards.
Genuine database/application instrumentation gaps remain marked. AWS billing
views remain separate for the planned AWS integration. Contour/Envoy provide this
lab's ingress; Kubernetes alone does not replace an external load balancer.
