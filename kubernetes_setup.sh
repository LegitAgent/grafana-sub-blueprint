#!/usr/bin/env bash

# NOTES:
# kube = apply manifests, inspect resources for kubernetes
# a remote for the CP of the kubernetes cluster
# kind = creates the kind clusters, loads imgs, exports kubeconfig
# creates containerized servers/nodes for kubernetes to run on

set -euo pipefail # exit on command errors or unset variables, for failures in pipeline
cd "$(dirname "$0")" # standardize root

# check required cli tools
for required in git podman podman.exe podman-compose helm kind.exe kubectl.exe openssl base64 curl.exe; do
    if ! command -v "$required" >/dev/null 2>&1; then
        printf 'Missing required command: %s\n' "$required" >&2
        exit 1
    fi
done

machine_cmd() (
    cd /mnt/c
    podman.exe machine "$@"
)

# get all podman instances by name
mapfile -t machines < <(
  machine_cmd list --format '{{.Name}}' | tr -d '\r'
)

# make select option
PS3="Choose a Podman machine: "
select machine in "${machines[@]}" "Create new"; do
  [[ -n "$machine" ]] || { echo "Invalid choice"; continue; }
  break
done

# collect data for new podman instance
if [[ "$machine" == "Create new" ]]; then
    read -r -p "Machine name: " new_machine
    
    read -r -p "CPUs [4]: " cpus
    cpus=${cpus:-4}
    if [[ ! "$cpus" =~ ^[1-9][0-9]*$ ]]; then
        echo "CPUs must be a positive whole number" >&2
        exit 1
    fi

    read -r -p "Memory in MiB [6144]: " memory_mib
    memory_mib=${memory_mib:-6144}
    if [[ ! "$memory_mib" =~ ^[1-9][0-9]*$ ]]; then
        echo "Memory space must be a positive whole number" >&2
        exit 1
    fi

    read -r -p "Disk in GiB [50]: " disk_gib
    disk_gib=${disk_gib:-50}
    if [[ ! "$disk_gib" =~ ^[1-9][0-9]*$ ]]; then
        echo "Disk space must be a positive whole number" >&2
        exit 1
    fi
    
    [[ -n "$new_machine" ]] || { echo "Machine name is required" >&2; exit 1; }
    machine_cmd init --provider wsl --rootful \
        --cpus "$cpus" \
        --memory "$memory_mib" \
        --disk-size "$disk_gib" \
        --now "$new_machine"
    
    machine=$new_machine
else
    # else, check if running
    state=$(machine_cmd inspect --format '{{.State}}' "$machine" | tr -d '\r')
    if [[ "$state" != "running" ]]; then
        machine_cmd start "$machine"
    fi
fi

rootful=$(machine_cmd inspect --format '{{.Rootful}}' "$machine" | tr -d '\r')
# verify if podman is using a rootful machine, if not, gtfo
if [[ "$rootful" != true ]]; then
    echo "This Kubernetes setup requires a rootful Podman machine." >&2
    exit 1
fi

# check which machine and socket name its in
socket_name=podman-root.sock
socket=""
for candidate in \
    "/mnt/wsl/podman-sockets/$machine/$socket_name" \
    "/mnt/wsl/podman-sockets/podman-$machine/$socket_name"; do
    if [[ -S "$candidate" ]]; then
        socket=$candidate
        break
    fi
done

# error check for no socket found
[[ -n "$socket" ]] || { echo "Socket not found for $machine" >&2; exit 1; }

export CONTAINER_HOST="unix://$socket"
export PODMAN_COMPOSE_PROVIDER=/usr/bin/podman-compose

podman compose build # create/update, don't start

# connect cluster to machine
cluster_name=observability-lab
connection="${machine}-root"

# WSLENV = carries settings across the WSL to Windows boundary, needed for WSL inits
# $@ passes function args into kind
# vital so it has same reference point, wrapper for kind.exe
kind_cmd() {
    KIND_EXPERIMENTAL_PROVIDER=podman \
    CONTAINER_CONNECTION="$connection" \
    WSLENV="${WSLENV:+$WSLENV:}KIND_EXPERIMENTAL_PROVIDER/w:CONTAINER_CONNECTION/w" \
        kind.exe "$@"
}

# if cluster alraedy exists
existing_clusters=$(kind_cmd get clusters | tr -d '\r')

if printf '%s\n' "$existing_clusters" | grep -Fxq "$cluster_name"; then
    echo "Using existing cluster: $cluster_name"

    podman.exe --connection "$connection" \
        start "${cluster_name}-control-plane"
else
    kind_cmd create cluster \
        --name "$cluster_name" \
        --config "$(wslpath -w "$PWD/kind-config.yaml")" \
        --wait 120s
fi

# The Kind node contains every Kubernetes workload; 2048 tasks was exhausted.
# Persist the lab PID budget on existing and freshly created node containers.
podman.exe --connection "$connection" update --pids-limit 8192 "${cluster_name}-control-plane"

# make own .kube directory for configs
mkdir -p "$HOME/.kube"
export KUBECONFIG="$HOME/.kube/${cluster_name}.yaml"

# save connection details for this kind cluster into the config file
kind_cmd export kubeconfig \
    --name "$cluster_name" \
    --kubeconfig "$(wslpath -w "$KUBECONFIG")" # convert to window filepath

# make it so that only the owner can read write
chmod 600 "$KUBECONFIG" 

# shortcut for kubectl for chosen cluster
# makes Windows kubectl use this scripts cluster connection file
kube_cmd() {
    kubectl.exe \
        --kubeconfig "$(wslpath -w "$KUBECONFIG")" \
        --context "kind-$cluster_name" \
        "$@"
}

# Match fresh Kind node labels on reused local clusters as well.
kube_cmd label nodes --all \
    topology.kubernetes.io/region=local \
    topology.kubernetes.io/zone=local-a --overwrite

# check if its rdy to go
kube_cmd wait --for=condition=Ready nodes --all --timeout=120s

# load all custom images into the kind node
images=(
    localhost/java-app-lab:db-2
    localhost/grafana-setup-lab:6
    localhost/otel-collector-setup-lab:2
    localhost/prometheus-setup-lab:2
    localhost/jaeger-setup-lab:1
)

# make an archive for imgs
archive=$(mktemp --suffix=.tar)
trap 'rm -f -- "$archive"' EXIT

# send images to archive
podman save \
    --format docker-archive \
    --output "$archive" \
    "${images[@]}"

# load them into kind, since docker-image expects images in Docker
kind_cmd load image-archive \
    "$(wslpath -w "$archive")" \
    --name "$cluster_name"

# INGRESS STUFF
# add contour stuff to cluster
helm repo add contour https://projectcontour.github.io/helm-charts/ \
    --force-update

helm repo update contour

# install/upgrade contour using our values to override chart defaults
helm upgrade --install contour contour/contour \
    --version 0.9.0 \
    --values contour-values.yaml \
    --namespace projectcontour \
    --create-namespace \
    --kube-context "kind-$cluster_name" \
    --wait \
    --timeout 5m

# ARGOCD STUFF
# add argocd namespace if none
kube_cmd create namespace argocd --dry-run=client -o yaml |
    kube_cmd apply -f -

# install argocd version
argocd_version=v3.6.4
kube_cmd apply --server-side \
    --namespace argocd \
    --filename "https://raw.githubusercontent.com/argoproj/argo-cd/${argocd_version}/manifests/install.yaml"

# wait for the init
kube_cmd --namespace argocd wait \
    --for=condition=Available deployment --all --timeout=300s
kube_cmd --namespace argocd rollout status \
    statefulset/argocd-application-controller --timeout=300s

# Keep existing credentials: changing the Secret does not change an initialized DB password.
existing_db_secret=$(kube_cmd --namespace default get secret postgresql-credentials \
    --ignore-not-found -o name | tr -d '\r')
if [[ -z "$existing_db_secret" ]]; then
    read -r -s -p "Choose the PostgreSQL labadmin password: " pg_password
    printf '\n'
    [[ -n "$pg_password" ]] || { echo "Database password cannot be empty" >&2; exit 1; }
    # Stream the Secret to kubectl; do not write credentials into the repository.
    password_b64=$(printf '%s' "$pg_password" | base64 | tr -d '\r\n')
    printf '{"apiVersion":"v1","kind":"Secret","metadata":{"name":"postgresql-credentials","namespace":"default"},"type":"Opaque","data":{"username":"bGFiYWRtaW4=","password":"%s"}}\n' "$password_b64" |
        kube_cmd apply -f -
    unset pg_password password_b64
fi

# auto fill argocd application
kube_cmd apply \
    --filename "$(wslpath -w "$PWD/argocd/observability-lab.yaml")"

# wait for live resource from git matches
kube_cmd --namespace argocd wait \
    application/observability-lab \
    --for=jsonpath='{.status.sync.status}'=Synced \
    --timeout=600s

# wait for health check
kube_cmd --namespace argocd wait \
    application/observability-lab \
    --for=jsonpath='{.status.health.status}'=Healthy \
    --timeout=600s

# make a https cert for ingress
# make cert dir for where TLS certs will be stored
cert_dir="$HOME/.local/share/observability-lab/tls"
mkdir -p "$cert_dir"
chmod 700 "$cert_dir"

if [[ ! -s "$cert_dir/tls.key" || ! -s "$cert_dir/tls.crt" ]] || \
    ! openssl x509 -checkend 86400 -noout -in "$cert_dir/tls.crt" >/dev/null 2>&1; then
    (
        umask 077

        openssl req -x509 -newkey rsa:2048 -nodes \
            -days 365 \
            -keyout "$cert_dir/tls.key" \
            -out "$cert_dir/tls.crt" \
            -subj "/CN=argocd.localhost" \
            -addext "subjectAltName=DNS:argocd.localhost"
    )
fi

# update/create kubernetes tls secret for argocd-local-tls in argocd namespace
kube_cmd --namespace argocd create secret tls argocd-local-tls \
    --cert="$(wslpath -w "$cert_dir/tls.crt")" \
    --key="$(wslpath -w "$cert_dir/tls.key")" \
    --dry-run=client -o yaml |
    kube_cmd apply -f -

# config for backend https server, contour has to use TLS when forwarding to port 443 argocd-server
kube_cmd --namespace argocd annotate service argocd-server \
    'projectcontour.io/upstream-protocol.tls=443' --overwrite

# apply ingress file
kube_cmd apply \
    --filename "$(wslpath -w "$PWD/argocd/ingress.yaml")"

# check windows-facing ingress routes, not only Kubernetes resource health.
check_ingress() {
    local label="$1" url="$2" address="$3" expected="$4"
    shift 4
    local response http_code body

    printf 'Checking %s ingress...\n' "$label"
    if response=$(curl.exe \
        --noproxy "*" \
        --fail --silent --show-error \
        --resolve "$address" \
        --connect-timeout 5 \
        --max-time 10 \
        --retry 12 \
        --retry-delay 2 \
        --retry-all-errors \
        --retry-max-time 120 \
        --write-out '\n%{http_code}' \
        "$@" "$url" 2>&1); then
        response=${response//$'\r'/}
        http_code=${response##*$'\n'}
        body=${response%$'\n'*}
        if [[ "$http_code" == 200 && "$body" =~ $expected ]]; then
            printf '%s ingress is responding correctly.\n' "$label"
            return 0
        fi
        printf '%s returned HTTP %s or an unexpected response.\n' "$label" "$http_code" >&2
    else
        printf '%s ingress request failed:\n%s\n' "$label" "${response:0:1000}" >&2
    fi

    printf 'Ingress verification failed for %s. Setup is not confirmed complete.\n' "$url" >&2
    printf 'Check Pod/Envoy readiness, Ingress routes, Kind port mappings, and Podman host forwarding.\n' >&2
    printf 'A healthy Argo CD Application does not prove the Windows-facing ports work.\n' >&2
    return 1
}

check_ingress 'Java app' \
    'http://app.localhost:9091/hello-world' \
    'app.localhost:9091:127.0.0.1' \
    '^Hello World!$'

check_ingress 'Grafana' \
    'http://grafana.localhost:9091/api/health' \
    'grafana.localhost:9091:127.0.0.1' \
    '"database"[[:space:]]*:[[:space:]]*"ok"'

# Trust this lab's certificate for this request; Windows trust settings are unchanged.
check_ingress 'Argo CD' \
    'https://argocd.localhost:9443/' \
    'argocd.localhost:9443:127.0.0.1' \
    'Argo CD' \
    --cacert "$(wslpath -w "$cert_dir/tls.crt")"

printf '\nObservability lab is synced and healthy.\n'
printf 'Java app: http://app.localhost:9091/hello-world\n'
printf 'Grafana:  http://grafana.localhost:9091\n'
printf 'Argo CD:  https://argocd.localhost:9443\n'
printf 'Argo CD username: admin\n'
printf 'Retrieve the initial password by running:\n'
printf "kubectl.exe --kubeconfig '%s' --context 'kind-%s' -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 --decode\n" \
    "$(wslpath -w "$KUBECONFIG")" \
    "$cluster_name"
