#!/usr/bin/env bash
set -euo pipefail

: "${MYSQL_DEFAULTS_FILE:?Set MYSQL_DEFAULTS_FILE to a protected client option file}"
[[ -r "$MYSQL_DEFAULTS_FILE" ]] || { echo "Cannot read client option file" >&2; exit 2; }
mode=$(stat -c '%a' "$MYSQL_DEFAULTS_FILE")
[[ "$mode" == 600 || "$mode" == 400 ]] || { echo "Client option file must be mode 0600 or 0400" >&2; exit 2; }
test_id=${1:-${REPLICATION_TEST_ID:-}}
[[ "$test_id" =~ ^[1-9][0-9]*$ ]] || { echo "Pass a positive replication_test id" >&2; exit 2; }
nodes=${MARIADB_NODES:-"10.40.20.11 10.40.20.12 10.40.20.13"}
read -r -a node_list <<< "$nodes"
client=(--defaults-extra-file="$MYSQL_DEFAULTS_FILE" --connect-timeout=5 --batch --skip-column-names)

for node in "${node_list[@]}"; do
  if ! count=$(mariadb "${client[@]}" --host="$node" -e "SELECT COUNT(*) FROM ha_demo.replication_test WHERE id = $test_id"); then
    echo "FAIL $node: database connection failed" >&2
    exit 1
  fi
  printf '%s record_id=%s rows=%s\n' "$node" "$test_id" "$count"
  [[ "$count" == 1 ]] || { echo "FAIL $node: record not visible" >&2; exit 1; }
done
