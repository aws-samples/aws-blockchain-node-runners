#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0

# BNB Smart Chain Sync Checker and Metrics Reporter
# Monitors BSC geth sync status and reports metrics to CloudWatch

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

# --- c1: BSC geth (execution client) ---
log "Querying BSC node at http://$EC2_INTERNAL_IP:8545"

# BEGIN blocks-behind (extracted by test/unit/blueprints/bnb-syncchecker.test.ts)
# Print how many blocks the node is behind the chain head, or the word "unknown"
# when that cannot be told. "unknown" is never reported as 0.
# eth_syncing=false is not proof of being synced (a node restored from a snapshot
# or still importing blocks can say false), so the head block's age is the reference.
# shortcut: blocks behind from head age uses the legacy 3 s block time, which is a
# lower bound on BSC (faster blocks since Lorentz/Maxwell); use a public RPC head if
# an exact number is needed.
# Args: EL block number (decimal, empty if the RPC failed), "true" if eth_syncing
# returned an object, its highestBlock (decimal, empty if none), head block
# timestamp (decimal, empty if unreadable), current time (epoch seconds).
compute_blocks_behind() {
    local el_block=$1 el_syncing=$2 highest=$3 head_ts=$4 now=$5
    local age
    if ! [[ "$el_block" =~ ^[0-9]+$ ]]; then echo unknown; return; fi
    if [ "$el_syncing" = "true" ]; then
        if [[ "$highest" =~ ^[0-9]+$ ]] && [ "$highest" -gt "$el_block" ]; then
            echo $((highest - el_block))
        else
            echo unknown
        fi
        return
    fi
    if [ "$el_block" -eq 0 ]; then echo unknown; return; fi
    if ! [[ "$head_ts" =~ ^[0-9]+$ ]] || [ "$head_ts" -eq 0 ]; then echo unknown; return; fi
    age=$((now - head_ts))
    if [ "$age" -le 30 ]; then
        echo 0
    else
        echo $((age / 3))
    fi
}
# END blocks-behind

# Empty values mean "could not read"; they are not reported as 0.
rpc() {
    curl -s --max-time 10 -X POST -H "Content-Type: application/json" \
        --data "$1" http://"$EC2_INTERNAL_IP":8545
}
dec_or_empty() {
    if [[ "$1" =~ ^0x[0-9a-fA-F]+$ ]]; then echo $((16#${1#0x})); fi
}

SYNC_STATUS=$(rpc '{"jsonrpc":"2.0","method":"eth_syncing","params":[],"id":1}' | jq -r ".result" 2>/dev/null)

c1_block_height=""
HIGHEST=""
HEAD_TS=""
EL_SYNCING=false
if [ "$SYNC_STATUS" = "false" ]; then
    BLOCK_HEX=$(rpc '{"jsonrpc":"2.0","method":"eth_getBlockByNumber","params":["latest",false],"id":1}' \
        | jq -r '.result.number // "", .result.timestamp // ""' 2>/dev/null)
    c1_block_height=$(dec_or_empty "$(echo "$BLOCK_HEX" | sed -n 1p)")
    HEAD_TS=$(dec_or_empty "$(echo "$BLOCK_HEX" | sed -n 2p)")
elif [ -n "$SYNC_STATUS" ] && [ "$SYNC_STATUS" != "null" ]; then
    EL_SYNCING=true
    c1_block_height=$(dec_or_empty "$(echo "$SYNC_STATUS" | jq -r ".currentBlock // empty" 2>/dev/null)")
    HIGHEST=$(dec_or_empty "$(echo "$SYNC_STATUS" | jq -r ".highestBlock // empty" 2>/dev/null)")
fi

c1_blocks_behind=$(compute_blocks_behind "$c1_block_height" "$EL_SYNCING" "$HIGHEST" "$HEAD_TS" "$(date +%s)")

log "BSC node: block_height=${c1_block_height:-unknown}, blocks_behind=$c1_blocks_behind"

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

log "Metrics reported to CloudWatch successfully"
log "Sync check complete"
exit 0
