#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0

# Ethereum Sync Checker and Metrics Reporter
# This script monitors both execution and consensus client synchronization status
# and reports metrics to CloudWatch

source /etc/cdk_environment

# Only run after initial setup is complete
if [ ! -f /data/init-completed ]; then
    echo "Node initialization not complete yet, skipping sync check"
    exit 0
fi

# Get instance metadata
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
INSTANCE_ID=$(curl -H "X-aws-ec2-metadata-token: $TOKEN" -s http://169.254.169.254/latest/meta-data/instance-id)
REGION=$(curl -H "X-aws-ec2-metadata-token: $TOKEN" -s http://169.254.169.254/latest/dynamic/instance-identity/document | jq -r .region)
TIMESTAMP=$(date +"%Y-%m-%dT%H:%M:%S%:z")
EC2_INTERNAL_IP=$(curl -H "X-aws-ec2-metadata-token: $TOKEN" -s http://169.254.169.254/latest/meta-data/local-ipv4)

log() {
    echo "[$(date '+%Y-%m-%dT%H:%M:%SZ')] [syncchecker] $1"
}

# Helper: safely parse a hex string to decimal. Returns 0 for invalid input.
safe_hex_to_dec() {
    local hex_val="${1#0x}"
    if [[ "$hex_val" =~ ^[0-9a-fA-F]+$ ]]; then
        echo $((16#${hex_val}))
    else
        echo 0
    fi
}

# BEGIN blocks-behind (extracted by test/unit/blueprints/ethereum-syncchecker.test.ts)
# Print how many blocks the execution client is behind the chain head, or the
# word "unknown" when that cannot be told. The chain head is the execution
# block number inside the consensus client's head block, because the execution
# client alone cannot know the head: eth_syncing=false or highestBlock only say
# what the client itself has seen (a client restored from a snapshot reports
# "synced" at the snapshot block). "unknown" is never reported as 0.
# Args: EL block number (decimal, empty if the RPC failed), "true" if eth_syncing
# returned an object, /eth/v1/node/syncing JSON, /eth/v2/beacon/blocks/head JSON.
compute_blocks_behind() {
    local el_block=$1 el_syncing=$2 cl_syncing=$3 cl_head=$4
    local head_slot is_syncing is_optimistic head_optimistic tip behind uncertain=false
    if ! [[ "$el_block" =~ ^[0-9]+$ ]]; then echo unknown; return; fi
    head_slot=$(jq -r '.data.head_slot // "0"' <<<"$cl_syncing" 2>/dev/null)
    if ! [[ "$head_slot" =~ ^[0-9]+$ ]] || [ "$head_slot" -eq 0 ]; then echo unknown; return; fi
    tip=$(jq -r '.data.message.body.execution_payload.block_number // empty' <<<"$cl_head" 2>/dev/null)
    if ! [[ "$tip" =~ ^[0-9]+$ ]] || [ "$tip" -eq 0 ]; then echo unknown; return; fi
    is_syncing=$(jq -r '.data.is_syncing // false' <<<"$cl_syncing" 2>/dev/null)
    is_optimistic=$(jq -r '.data.is_optimistic // false' <<<"$cl_syncing" 2>/dev/null)
    head_optimistic=$(jq -r '.execution_optimistic // false' <<<"$cl_head" 2>/dev/null)
    # A head that is not fully validated, or a consensus client that is still
    # syncing, may be behind the real head, and so may an execution client that
    # is itself still syncing. Such a state can show a gap but never a clean 0.
    if [ "$is_syncing" != "false" ] || [ "$is_optimistic" != "false" ] \
        || [ "$head_optimistic" != "false" ] || [ "$el_syncing" = "true" ]; then
        uncertain=true
    fi
    behind=$((tip - el_block))
    if [ "$behind" -gt 0 ]; then
        echo "$behind"
    elif [ "$uncertain" = "true" ]; then
        echo unknown
    else
        echo 0
    fi
}
# END blocks-behind

# --- c1: Execution client ---
log "Querying execution client at http://$EC2_INTERNAL_IP:8545"

EXECUTION_SYNC_STATUS=$(curl -s --max-time 10 -X POST -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"eth_syncing","params":[],"id":1}' \
    http://$EC2_INTERNAL_IP:8545 | jq -r ".result")

# Empty values mean "could not read"; they are not reported as 0.
EXECUTION_CURRENT_BLOCK=""
EXECUTION_IS_SYNCING=false
if [ "$EXECUTION_SYNC_STATUS" = "false" ]; then
    EXECUTION_BLOCK_HEX=$(curl -s --max-time 10 -X POST -H "Content-Type: application/json" \
        --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
        http://$EC2_INTERNAL_IP:8545 | jq -r ".result")
    if [[ "$EXECUTION_BLOCK_HEX" =~ ^0x[0-9a-fA-F]+$ ]]; then
        EXECUTION_CURRENT_BLOCK=$(safe_hex_to_dec "$EXECUTION_BLOCK_HEX")
    fi
elif [ -n "$EXECUTION_SYNC_STATUS" ] && [ "$EXECUTION_SYNC_STATUS" != "null" ]; then
    EXECUTION_IS_SYNCING=true
    EXECUTION_CURRENT_HEX=$(echo "$EXECUTION_SYNC_STATUS" | jq -r ".currentBlock // \"0x0\"")
    EXECUTION_CURRENT_BLOCK=$(safe_hex_to_dec "$EXECUTION_CURRENT_HEX")
fi

# --- c2: Consensus client ---
log "Querying consensus client at http://$EC2_INTERNAL_IP:5052"

CONSENSUS_SYNC_JSON=$(curl -s --max-time 10 http://$EC2_INTERNAL_IP:5052/eth/v1/node/syncing)
CONSENSUS_SYNC_STATUS=$(echo "$CONSENSUS_SYNC_JSON" | jq -r ".data" 2>/dev/null)

CONSENSUS_HEAD_SLOT=""
CONSENSUS_SYNC_DISTANCE=""
if [ -n "$CONSENSUS_SYNC_STATUS" ] && [ "$CONSENSUS_SYNC_STATUS" != "null" ]; then
    # sync_distance is the number of slots between the node's head and the network head.
    # During initial sync this will be large (thousands of slots), which is expected.
    CONSENSUS_SYNC_DISTANCE=$(echo "$CONSENSUS_SYNC_STATUS" | jq -r ".sync_distance // 0")
    CONSENSUS_HEAD_SLOT=$(echo "$CONSENSUS_SYNC_STATUS" | jq -r ".head_slot // 0")
fi

# --- c1 blocks behind: distance to the chain head as the consensus client sees it ---
CONSENSUS_HEAD_JSON=$(curl -s --max-time 30 -H "Accept: application/json" \
    http://$EC2_INTERNAL_IP:5052/eth/v2/beacon/blocks/head)
EXECUTION_BLOCKS_BEHIND=$(compute_blocks_behind "$EXECUTION_CURRENT_BLOCK" "$EXECUTION_IS_SYNCING" \
    "$CONSENSUS_SYNC_JSON" "$CONSENSUS_HEAD_JSON")

log "Execution: block_height=${EXECUTION_CURRENT_BLOCK:-unknown}, blocks_behind=$EXECUTION_BLOCKS_BEHIND"
log "Consensus: head_slot=${CONSENSUS_HEAD_SLOT:-unknown}, sync_distance=${CONSENSUS_SYNC_DISTANCE:-unknown}"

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
put_metric c1_block_height "$EXECUTION_CURRENT_BLOCK"
put_metric c1_blocks_behind "$EXECUTION_BLOCKS_BEHIND"
put_metric c2_block_height "$CONSENSUS_HEAD_SLOT"
put_metric c2_blocks_behind "$CONSENSUS_SYNC_DISTANCE"

log "Metrics reported to CloudWatch successfully"
