#!/bin/bash
# Nagios NRPE plugin to verify all AiInterview Docker containers are running.

CONTAINERS=("react_frontend" "node_backend" "python_backend" "mongo_db")
MISSING_OR_STOPPED=()
UNHEALTHY=()

if ! command -v docker >/dev/null 2>&1; then
    echo "CRITICAL: docker CLI not found on host"
    exit 2
fi

for container in "${CONTAINERS[@]}"; do
    running=$(docker inspect -f '{{.State.Running}}' "$container" 2>/dev/null)
    if [ "$running" != "true" ]; then
        MISSING_OR_STOPPED+=("$container")
        continue
    fi

    health=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$container" 2>/dev/null)
    if [ "$health" = "unhealthy" ]; then
        UNHEALTHY+=("$container")
    fi
done

if [ ${#MISSING_OR_STOPPED[@]} -gt 0 ]; then
    echo "CRITICAL: Containers not running: ${MISSING_OR_STOPPED[*]}"
    exit 2
fi

if [ ${#UNHEALTHY[@]} -gt 0 ]; then
    echo "WARNING: Containers unhealthy: ${UNHEALTHY[*]}"
    exit 1
fi

echo "OK: All 4 AiInterview containers running (${CONTAINERS[*]})"
exit 0
