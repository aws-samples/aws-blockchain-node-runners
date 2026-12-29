#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0

# Base Sync Checker and Metrics Reporter
# Monitors execution client (op-geth or reth) and op-node (rollup) sync status
# Reports metrics to CloudWatch and controls traffic shaping
#
# Port mapping (from upstream base/base docker-compose.yml):
#   - Execution RPC:  host 8545 -> container 8545
#   - Op-node RPC:    host 7545 -> container 8545

source /etc/cdk_environment

# Only run after initial setup is complete
if [ ! -f /data/init-completed ]; then
    echo "Node initialization not complete yet, skipping sync check"
    exit 0
fi

# Configuration
TRAFFIC_SHAPING_ENABLED="${TRAFFIC_SHAPING_ENABLED:-false}"
TRAFFIC_SHAPING_MAX_BLOCKS_BEHIND="${TRAFFIC_SHAPING_MAX_BLOCKS_BEHIND:-10}"

# Detect execution client from CLIENT_CONFIG
if echo "$CLIENT_CONFIG" | grep -q "reth"; then
    EXECUTION_CLIENT="reth"
elif echo "$CLIENT_CONFIG" | grep -q "nethermind"; then
    EXECUTION_CLIENT="nethermind"
else
    EXECUTION_CLIENT="geth"
fi

# Upstream docker-compose.yml exposes:
#   execution RPC on host port 8545
#   op-node RPC on host port 7545
EXECUTION_RPC="http://localhost:8545"
OPNODE_RPC="http://localhost:7545"

# Get instance metadata
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
INSTANCE_ID=$(curl -H "X-aws-ec2-metadata-token: $TOKEN" -s http://169.254.169.254/latest/meta-data/instance-id)
REGION=$(curl -H "X-aws-ec2-metadata-token: $TOKEN" -s http://169.254.169.254/latest/dynamic/instance-identity/document | jq -r .region)
TIMESTAMP=$(date +"%Y-%m-%dT%H:%M:%S%:z")

log() {
    echo "[$(date '+%Y-%m-%dT%H:%M:%SZ')] [syncchecker] $1"
}

# Parse a 0x hex string to decimal; print nothing when it is not hex, so a failed
# read is never mistaken for block 0.
dec_or_empty() {
    if [[ "$1" =~ ^0x[0-9a-fA-F]+$ ]]; then echo $((16#${1#0x})); fi
}

# Parse a hex string to decimal; returns 0 for invalid input (used for the
# healing counters only, where 0 is the right default).
safe_hex_to_dec() {
    local hex_val="${1#0x}"
    if [[ "$hex_val" =~ ^[0-9a-fA-F]+$ ]]; then
        echo $((16#${hex_val}))
    else
        echo 0
    fi
}

# BEGIN blocks-behind (extracted by test/unit/blueprints/base-syncchecker.test.ts)
# Print how many blocks the execution client is behind op-node's unsafe head, or
# the word "unknown" when that cannot be told. "unknown" is never reported as 0.
# Args: EL block number (decimal, empty if the RPC failed), "true" if eth_syncing
# returned an object, op-node unsafe_l2 number (decimal, empty or 0 if op-node
# did not answer).
compute_blocks_behind() {
    local el_block=$1 el_syncing=$2 unsafe=$3 behind
    if ! [[ "$el_block" =~ ^[0-9]+$ ]]; then echo unknown; return; fi
    if ! [[ "$unsafe" =~ ^[0-9]+$ ]] || [ "$unsafe" -eq 0 ]; then echo unknown; return; fi
    behind=$((unsafe - el_block))
    if [ "$behind" -gt 0 ]; then
        echo "$behind"
    elif [ "$el_syncing" = "true" ]; then
        echo unknown
    else
        echo 0
    fi
}
# END blocks-behind

# --- c2: op-node (rollup node) — queried first as source of truth for chain tip ---
# op-node's unsafe_l2 is the L2 chain tip regardless of the execution client's
# sync phase. When op-node does not answer, the tip is unknown and nothing is
# reported for it (not 0).
log "Querying op-node at $OPNODE_RPC"

ROLLUP_SYNC=$(curl -s --max-time 10 -X POST -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"optimism_syncStatus","params":[],"id":1}' \
    "$OPNODE_RPC" 2>/dev/null)

UNSAFE_BLOCK=$(echo "$ROLLUP_SYNC" | jq -r ".result.unsafe_l2.number // empty" 2>/dev/null)
SAFE_BLOCK=$(echo "$ROLLUP_SYNC" | jq -r ".result.safe_l2.number // empty" 2>/dev/null)
c2_block_height=""
c2_blocks_behind=""
if [[ "$UNSAFE_BLOCK" =~ ^[0-9]+$ ]] && [ "$UNSAFE_BLOCK" -gt 0 ] && [[ "$SAFE_BLOCK" =~ ^[0-9]+$ ]]; then
    c2_block_height=$UNSAFE_BLOCK
    c2_blocks_behind=$((UNSAFE_BLOCK - SAFE_BLOCK))
    if [ "$c2_blocks_behind" -lt 0 ]; then c2_blocks_behind=0; fi
else
    UNSAFE_BLOCK=""
fi

log "op-node: block_height=${c2_block_height:-unknown}, blocks_behind=${c2_blocks_behind:-unknown}"

# --- c1: execution client (op-geth or reth) ---
log "Querying execution client ($EXECUTION_CLIENT) at $EXECUTION_RPC"

EXECUTION_SYNC_STATUS=$(curl -s --max-time 10 -X POST -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"eth_syncing","params":[],"id":1}' \
    "$EXECUTION_RPC" | jq -r ".result" 2>/dev/null)

c1_block_height=""
EL_SYNCING=false
if [ "$EXECUTION_SYNC_STATUS" = "false" ]; then
    EXECUTION_BLOCK_HEX=$(curl -s --max-time 10 -X POST -H "Content-Type: application/json" \
        --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
        "$EXECUTION_RPC" | jq -r ".result" 2>/dev/null)
    c1_block_height=$(dec_or_empty "$EXECUTION_BLOCK_HEX")
elif [ -n "$EXECUTION_SYNC_STATUS" ] && [ "$EXECUTION_SYNC_STATUS" != "null" ]; then
    EL_SYNCING=true
    c1_block_height=$(dec_or_empty "$(echo "$EXECUTION_SYNC_STATUS" | jq -r ".currentBlock // empty" 2>/dev/null)")
fi

c1_blocks_behind=$(compute_blocks_behind "$c1_block_height" "$EL_SYNCING" "$UNSAFE_BLOCK")
log "$EXECUTION_CLIENT: block_height=${c1_block_height:-unknown}, blocks_behind=$c1_blocks_behind"

# Publish one metric; publish nothing when the value is unknown, so a gap in the
# graph shows "no data" instead of a false 0.
put_metric() {
    local name=$1 value=$2
    if ! [[ "$value" =~ ^[0-9]+$ ]]; then
        log "Not reporting $name: value unknown"
        return 0
    fi
    aws cloudwatch put-metric-data \
        --namespace "CWAgent" \
        --metric-name "$name" \
        --value "$value" \
        --timestamp "$TIMESTAMP" \
        --dimensions "InstanceId=$INSTANCE_ID" \
        --region "$REGION"
}

# --- Report metrics to CloudWatch ---
put_metric c1_block_height "$c1_block_height"
put_metric c1_blocks_behind "$c1_blocks_behind"
put_metric c2_block_height "$c2_block_height"
put_metric c2_blocks_behind "$c2_blocks_behind"

log "Metrics reported to CloudWatch successfully"

# Unreadable height counts as 0 below (no stall tracking, no traffic shaping).
c1_height_num=${c1_block_height:-0}

# --- Snap sync stall detection (geth only) ---
# Reth does not use snap sync and does not suffer from the stall issue.
# This watchdog is only active for geth deployments.
#
# op-geth snap sync can stall permanently when the pivot moves during state healing.
# See: https://github.com/ethereum/go-ethereum/issues/26429
#
# IMPORTANT: Do NOT restart during state healing — currentBlock is frozen at the snap
# pivot by design while trie nodes are downloaded.

if [ "$EXECUTION_CLIENT" = "geth" ]; then
    IS_STATE_HEALING=false
    if [ "$EXECUTION_SYNC_STATUS" != "false" ]; then
        HEALING_HEX=$(echo "$EXECUTION_SYNC_STATUS" | jq -r '.healingTrienodes // "0x0"' 2>/dev/null || echo "0x0")
        HEALED_HEX=$(echo "$EXECUTION_SYNC_STATUS"  | jq -r '.healedTrienodes  // "0x0"' 2>/dev/null || echo "0x0")
        HEALING_DEC=$(safe_hex_to_dec "$HEALING_HEX")
        HEALED_DEC=$(safe_hex_to_dec "$HEALED_HEX")
        if [ "${HEALING_DEC:-0}" -gt 0 ] || [ "${HEALED_DEC:-0}" -gt 0 ]; then
            IS_STATE_HEALING=true
            log "State healing in progress (healingTrienodes=$HEALING_DEC, healedTrienodes=$HEALED_DEC), skipping stall watchdog"
        fi
    fi

    STALL_COUNT_FILE="/tmp/geth_sync_stall_count"
    STALL_BLOCK_FILE="/tmp/geth_last_sync_block"
    STALL_THRESHOLD=15  # ~15 minutes with 60s check interval

    if [ "$EXECUTION_SYNC_STATUS" != "false" ] && [ "$c1_height_num" -gt 0 ] && [ "$IS_STATE_HEALING" = "false" ]; then
        LAST_BLOCK=$(cat "$STALL_BLOCK_FILE" 2>/dev/null || echo 0)
        if [ "$c1_height_num" -eq "$LAST_BLOCK" ]; then
            STALL_COUNT=$(( $(cat "$STALL_COUNT_FILE" 2>/dev/null || echo 0) + 1 ))
            echo "$STALL_COUNT" > "$STALL_COUNT_FILE"
            log "Sync stall detected: block $c1_height_num unchanged for $STALL_COUNT consecutive checks (threshold: $STALL_THRESHOLD)"
            if [ "$STALL_COUNT" -ge "$STALL_THRESHOLD" ]; then
                log "op-geth snap sync stalled at block $c1_height_num for $STALL_COUNT checks, restarting execution container"
                docker restart execution
                echo 0 > "$STALL_COUNT_FILE"
                rm -f "$STALL_BLOCK_FILE"
                log "Execution container restarted, stall counter reset"
            fi
        else
            echo 0 > "$STALL_COUNT_FILE"
            echo "$c1_height_num" > "$STALL_BLOCK_FILE"
        fi
    else
        echo 0 > "$STALL_COUNT_FILE"
        rm -f "$STALL_BLOCK_FILE"
    fi
fi

# --- Traffic shaping control ---
if [ "$TRAFFIC_SHAPING_ENABLED" != "true" ]; then
    log "Traffic shaping is not enabled, skipping"
    exit 0
fi

if ! systemctl list-unit-files | grep -q "net-rules.service"; then
    log "net-rules.service not found, traffic shaping not available"
    exit 1
fi

# Guard: block_height=0 means the node has not yet produced a valid chain head.
# This occurs during initial sync when the derivation pipeline has not caught up.
# Treat this as "still initializing" — do not activate traffic shaping.
if [ "$c1_height_num" -eq 0 ] || [ "$c1_blocks_behind" = "unknown" ]; then
    log "Execution client height or chain head unknown (initial sync not complete), skipping traffic shaping"
    if systemctl is-active --quiet net-rules.service; then
        log "Disabling traffic shaping during initial sync"
        systemctl stop net-rules.service || log "Failed to stop net-rules.service"
    fi
elif [ "$c1_blocks_behind" -le 0 ]; then
    if systemctl is-active --quiet net-rules.service; then
        log "Node is synced (blocks_behind=$c1_blocks_behind), traffic shaping already active"
    else
        log "Node is synced (blocks_behind=$c1_blocks_behind), enabling traffic shaping"
        systemctl start net-rules.service || log "Failed to start net-rules.service"
    fi
elif [ "$c1_blocks_behind" -gt "$TRAFFIC_SHAPING_MAX_BLOCKS_BEHIND" ]; then
    if systemctl is-active --quiet net-rules.service; then
        log "Node is behind ($c1_blocks_behind > $TRAFFIC_SHAPING_MAX_BLOCKS_BEHIND), disabling traffic shaping"
        systemctl stop net-rules.service || log "Failed to stop net-rules.service"
    fi
else
    log "Node within acceptable range (blocks_behind=$c1_blocks_behind)"
fi

log "Sync check complete"
exit 0
