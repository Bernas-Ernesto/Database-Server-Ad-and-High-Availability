#!/usr/bin/env bash
set -euo pipefail

: "${MYSQL_DEFAULTS_FILE:?Set MYSQL_DEFAULTS_FILE to a protected client option file}"
[[ -r "$MYSQL_DEFAULTS_FILE" ]] || { echo "Cannot read client option file" >&2; exit 2; }
mode=$(stat -c '%a' "$MYSQL_DEFAULTS_FILE")
[[ "$mode" == 600 || "$mode" == 400 ]] || { echo "Client option file must be mode 0600 or 0400" >&2; exit 2; }
nodes=${MARIADB_NODES:-"10.40.20.11 10.40.20.12 10.40.20.13"}
read -r -a node_list <<< "$nodes"
client=(--defaults-extra-file="$MYSQL_DEFAULTS_FILE" --connect-timeout=5 --batch --skip-column-names)
provider_baseline=

for node in "${node_list[@]}"; do
  if ! status=$(mariadb "${client[@]}" --host="$node" -e "SHOW GLOBAL STATUS WHERE Variable_name IN ('wsrep_cluster_size','wsrep_cluster_status','wsrep_ready','wsrep_local_state_comment','wsrep_provider_version')"); then
    echo "FAIL $node: database connection failed" >&2
    exit 1
  fi
  value() { awk -F '\t' -v key="$1" '$1 == key {print $2}' <<< "$status"; }
  size=$(value wsrep_cluster_size)
  cluster=$(value wsrep_cluster_status)
  ready=$(value wsrep_ready)
  state=$(value wsrep_local_state_comment)
  provider=$(value wsrep_provider_version)
  printf '%s cluster_size=%s cluster_status=%s wsrep_ready=%s local_state=%s provider=%s\n' "$node" "$size" "$cluster" "$ready" "$state" "$provider"
  [[ "$size" == 3 && "$cluster" == Primary && "$ready" == ON && "$state" == Synced ]] || {
    echo "FAIL $node: node is not in the expected healthy three-node state" >&2
    exit 1
  }
  [[ -n "$provider" ]] || { echo "FAIL $node: provider version unavailable" >&2; exit 1; }
  if [[ -z "$provider_baseline" ]]; then
    provider_baseline=$provider
  elif [[ "$provider" != "$provider_baseline" ]]; then
    echo "FAIL $node: Galera provider version differs from first node" >&2
    exit 1
  fi
done
