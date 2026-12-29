#!/bin/bash
# Wait up to 30s for LMS HTTP JSON-RPC to be ready
for i in $(seq 1 30); do
  if curl -s --max-time 2 http://127.0.0.1:9000/jsonrpc.js >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

# Trigger fast incremental rescan (look for new/changed files on mounted drives)
curl -s --max-time 5 -X POST -H "Content-Type: application/json" \
  -d '{"id":1,"method":"slim.request","params":["-",["rescan"]]}' \
  http://127.0.0.1:9000/jsonrpc.js >/dev/null 2>&1 || true
