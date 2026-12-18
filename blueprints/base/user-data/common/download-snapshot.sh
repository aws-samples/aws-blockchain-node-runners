#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0

# Base - Snapshot Download Helper (V2 storage)
#
# Usage: download-snapshot.sh <client> <base_node_tag>
#   client:        "reth" (only reth has V2 snapshots; other clients are skipped)
#   base_node_tag: the pinned base/base release tag from the configuration file
#
# Environment variables (from /etc/cdk_environment):
#   SNAPSHOT_ENABLED  - "true" to enable, anything else to skip
#   BC_NETWORK        - "base-mainnet" or "base-sepolia"
#
# Base stopped publishing V1 snapshots on 2026-10-05. Only V2 snapshots are
# available, and they are fetched with `base-reth-node download`, not with a
# single archive URL. The command runs from the published image for the pinned
# release tag (ghcr.io/base/node:<tag>), so no extra install is needed and the
# client version matches the one built later in node.sh.
#
# Disk: the tool keeps the downloaded segments on the same volume while it
# extracts them. Smoke-tested on Base Sepolia with --full: 496 GB download plus
# 736 GB extracted; a 1000 GB volume ran out of space. Allow at least 1800 GB
# on EBS for Sepolia (mainnet --full is ~1.5 TB download, so allow ~4 TB).
# The instance-store samples already have enough room.
#
# shortcut: always downloads the --full preset (no SNAPSHOT_PRESET variable);
# add one if users need --minimal or --archive.
#
# Reference: https://docs.base.org/base-chain/node-operators/snapshots
#
# Exit codes:
#   0 - snapshot downloaded, OR skipped (already done / not enabled / not reth)
#   1 - download failed (node.sh continues and the node syncs from genesis)

set -eo pipefail

CLIENT="${1:?Usage: download-snapshot.sh <client> <base_node_tag>}"
BASE_NODE_TAG="${2:?Usage: download-snapshot.sh <client> <base_node_tag>}"

source /etc/cdk_environment 2>/dev/null || true

SNAPSHOT_ENABLED="${SNAPSHOT_ENABLED:-false}"

if [ "$SNAPSHOT_ENABLED" != "true" ]; then
    echo "Snapshot download not enabled, skipping"
    exit 0
fi

if [ "$CLIENT" != "reth" ]; then
    echo "V2 snapshots exist only for base-reth-node, skipping for client '$CLIENT'"
    exit 0
fi

if [ -f /data/snapshot_downloaded ]; then
    echo "Snapshot already downloaded, skipping"
    exit 0
fi

# Only restore into an empty data directory (no prior sync).
if [ -d /data/db ] || [ -d /data/static_files ]; then
    echo "Data directory already contains chain data, skipping snapshot download"
    exit 0
fi

if [ "$BC_NETWORK" = "base-mainnet" ]; then
    CHAIN="base"
else
    CHAIN="base-sepolia"
fi

# The tag comes from our own configuration file, but it ends up in an image
# reference run as root, so accept only a plain release tag.
if ! [[ "$BASE_NODE_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.]+)?$ ]]; then
    echo "WARNING: base_node_tag '$BASE_NODE_TAG' is not a release tag, skipping snapshot download"
    exit 1
fi

IMAGE="ghcr.io/base/node:${BASE_NODE_TAG}"
echo "Downloading Base V2 snapshot (chain: $CHAIN, preset: --full) with $IMAGE..."
docker pull "$IMAGE"

# --resumable lets a re-run continue a partial download.
if ! docker run --rm -v /data:/data --entrypoint ./base-reth-node "$IMAGE" \
        download --full --datadir /data --chain "$CHAIN" --resumable; then
    echo "WARNING: Snapshot download failed. Falling back to genesis sync."
    exit 1
fi

touch /data/snapshot_downloaded
echo "Snapshot downloaded successfully"
