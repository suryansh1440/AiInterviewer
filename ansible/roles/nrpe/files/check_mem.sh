#!/bin/bash
# Nagios NRPE plugin to check system memory usage percentage.

WARN=${1:-80}
CRIT=${2:-90}

read -r total used <<< "$(free -m | awk '/^Mem:/ {print $2, $3}')"
if [ -z "$total" ] || [ "$total" -eq 0 ]; then
    echo "UNKNOWN: Could not read memory stats"
    exit 3
fi

pct=$(( used * 100 / total ))

if [ "$pct" -ge "$CRIT" ]; then
    echo "CRITICAL: Memory usage at ${pct}% (${used}MB/${total}MB) | mem_pct=${pct}%;${WARN};${CRIT};0;100"
    exit 2
elif [ "$pct" -ge "$WARN" ]; then
    echo "WARNING: Memory usage at ${pct}% (${used}MB/${total}MB) | mem_pct=${pct}%;${WARN};${CRIT};0;100"
    exit 1
fi

echo "OK: Memory usage at ${pct}% (${used}MB/${total}MB) | mem_pct=${pct}%;${WARN};${CRIT};0;100"
exit 0
