#!/usr/bin/env bash
# What a failed run needs to explain itself: which pods are not ready and why.
# Prints nodes, every pod that is not Running/Completed with its description and
# the last log lines of its containers, and the cluster's warning events.
# Used by CI when a step fails; locally: make diagnose.
set -uo pipefail

section() { printf '\n===== %s =====\n' "$1"; }

section "nodes"
kubectl get nodes -o wide

section "pods that are not running or completed"
not_ready=$(kubectl get pods -A --no-headers \
  -o custom-columns=NS:.metadata.namespace,NAME:.metadata.name,PHASE:.status.phase,READY:.status.containerStatuses[*].ready \
  | awk '$3 != "Succeeded" && ($3 != "Running" || $4 ~ /false/) {print $1 "/" $2}')
if [[ -z "$not_ready" ]]; then
  echo "none"
fi
for pod in $not_ready; do
  ns=${pod%%/*} name=${pod#*/}
  section "describe $pod"
  # The Events at the end say why: image pull errors, scheduling, probes, OOM.
  kubectl describe pod -n "$ns" "$name" | sed -n '/^Containers:/,$p'
  section "logs $pod (last 30 lines per container)"
  kubectl logs -n "$ns" "$name" --all-containers --tail=30 2>&1 || true
done

section "warning events, newest last"
kubectl get events -A --field-selector type=Warning --sort-by=.lastTimestamp 2>&1 | tail -40
