#!/bin/bash
set -euo pipefail
# Expand gateway variables inside the sandbox.
# shellcheck disable=SC2016
sbx exec --workdir /tmp "${SBX_SANDBOX_NAME:?}" bash -lc '
  command -v agy >/dev/null || exit 0
  agy mcp add --type http --header "Authorization: Bearer ${MCP_SENTINEL_TOKEN_NAME:-proxy-managed}" mcp-gateway "${MCP_GATEWAY_URL:-http://mcp-gateway.docker.internal/mcp}"
'
