#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0

# Solana Protocol Node Initialization Script
# Sets up the Agave or Frankendancer validator client natively (no Docker)
# and starts it as a systemd service.
# Client detection is based on the CLIENT_CONFIG prefix:
#   - "agave*"          → builds Agave via build-solana.sh, runs as bcuser
#   - "frankendancer*"  → builds Frankendancer via build-frankendancer.sh, runs as root (drops to bcuser internally)

set -e

echo "Starting Solana node setup..."

# Source environment variables
source /etc/cdk_environment

# Ensure all helper scripts are executable
chmod +x /opt/blueprints/user-data/common/setup-configuration.sh 2>/dev/null || true
chmod +x /opt/blueprints/user-data/common/build-solana.sh 2>/dev/null || true
chmod +x /opt/blueprints/user-data/common/build-frankendancer.sh 2>/dev/null || true
chmod +x /opt/blueprints/user-data/common/configure-monitoring.sh 2>/dev/null || true
chmod +x /opt/blueprints/user-data/common/wait-for-rpc.sh 2>/dev/null || true

# Validate required variables
if [ -z "${BC_NETWORK:-}" ]; then
    echo "ERROR: BC_NETWORK is not set"
    exit 1
fi

if [ -z "${CLIENT_CONFIG:-}" ]; then
    echo "ERROR: CLIENT_CONFIG is not set"
    exit 1
fi

echo "Network: $BC_NETWORK"
echo "Client Configuration: $CLIENT_CONFIG"
echo "Deployment Mode: ${DEPLOYMENT_MODE:-single-node}"

# Detect client type from CLIENT_CONFIG prefix
case "$CLIENT_CONFIG" in
    frankendancer*)
        CLIENT_TYPE="frankendancer"
        ;;
    agave*)
        CLIENT_TYPE="agave"
        ;;
    *)
        echo "ERROR: Unrecognized client prefix in CLIENT_CONFIG: $CLIENT_CONFIG"
        echo "Supported prefixes: agave, frankendancer"
        exit 1
        ;;
esac

echo "Detected client type: $CLIENT_TYPE"

# Derive the build version from the configuration file name, which is the
# single source of truth. The version is everything between the client prefix
# and the "-rpc-(base|extended).sh" suffix, so it also captures prerelease
# tags such as release candidates:
#   "agave-3.1.14-rpc-base.sh"            -> "3.1.14"
#   "agave-4.0.3-rpc-extended.sh"         -> "4.0.3"
#   "agave-4.3.2-rpc-base.sh"             -> "4.3.2"
#   "frankendancer-0.1204.40300-rpc-base.sh" -> "0.1204.40300"
BUILD_VERSION=$(echo "$CLIENT_CONFIG" | sed -E 's/^[a-z]+-(.+)-rpc-(base|extended)\.sh$/\1/')
if [ -z "$BUILD_VERSION" ] || [ "$BUILD_VERSION" = "$CLIENT_CONFIG" ]; then
    echo "ERROR: Could not parse client version from CLIENT_CONFIG: $CLIENT_CONFIG"
    exit 1
fi
echo "Client Version (from config name): $BUILD_VERSION"

# Apply Solana-specific system tuning
echo "Applying Solana system tuning..."
/opt/blueprints/user-data/common/setup-configuration.sh

# Build and install client binaries based on detected client type
case "$CLIENT_TYPE" in
    frankendancer)
        echo "Building Frankendancer binaries for version $BUILD_VERSION..."
        /opt/blueprints/user-data/common/build-frankendancer.sh "$BUILD_VERSION"
        ;;
    agave)
        echo "Building Agave binaries for version $BUILD_VERSION..."
        /opt/blueprints/user-data/common/build-solana.sh "$BUILD_VERSION"
        ;;
esac

# Set up node identity keypair
echo "Setting up node identity..."
mkdir -p /home/bcuser/config
chown -R bcuser:bcuser /home/bcuser

if [ "${SOLANA_NODE_IDENTITY_SECRET_ARN:-none}" != "none" ]; then
    echo "Retrieving node identity from AWS Secrets Manager: $SOLANA_NODE_IDENTITY_SECRET_ARN"
    aws secretsmanager get-secret-value \
        --secret-id "$SOLANA_NODE_IDENTITY_SECRET_ARN" \
        --query SecretString \
        --output text \
        --region "$AWS_REGION" > /home/bcuser/config/validator-keypair.json
    echo "Node identity retrieved from Secrets Manager"
elif [ -s /home/bcuser/config/validator-keypair.json ]; then
    # Re-run (config change / client upgrade): keep the node's identity.
    echo "Existing node identity found, keeping it"
else
    echo "Generating new node identity keypair..."
    case "$CLIENT_TYPE" in
        frankendancer)
            # fdctl rejects root execution ("firedancer cannot run as root");
            # run as bcuser, same pattern as the agave case.
            su -c "/home/bcuser/bin/fdctl keys new /home/bcuser/config/validator-keypair.json" bcuser
            ;;
        agave)
            su -c "/home/bcuser/bin/solana-keygen new --no-passphrase -o /home/bcuser/config/validator-keypair.json" bcuser
            ;;
    esac
    echo "New node identity generated"
fi

chown bcuser:bcuser /home/bcuser/config/validator-keypair.json
chmod 600 /home/bcuser/config/validator-keypair.json

# Create ledger directory
mkdir -p /data/data/ledger
chown -R bcuser:bcuser /data
chown -R bcuser:bcuser /accounts

# Create symlink for convenience
# -n: replace an existing link instead of creating one inside the ledger (re-runs)
ln -sfn /data/data/ledger /home/bcuser/ledger 2>/dev/null || true

# Restore from Blockchain Snapshots on AWS. The Solana snapshot is a set of
# archives (full, incremental, genesis) that the validator unpacks itself, so
# they go into the ledger directory, where it looks for local snapshots. The
# Agave configurations then start with --no-snapshot-fetch, and the
# Frankendancer ones with snapshot_fetch = false (see configurations/).
LEDGER=/data/data/ledger

# The incremental archive is published to a fixed S3 key that is overwritten
# about hourly, so it can change between the catalog read and its download at
# the end of a restore. The file then holds a newer bank than its name
# (incremental-snapshot-<base>-<slot>-<hash>) says, and the validator refuses
# to start ("snapshot slot mismatch"). Remove such a file: the validator then
# starts from the full archive and replays the extra slots.
remove_mismatched_incremental() {
    local archive named bank
    for archive in "$LEDGER"/incremental-snapshot-*.tar.zst; do
        [ -f "$archive" ] || continue
        named=$(basename "$archive" | cut -d- -f4)
        bank=$(zstd -dc "$archive" 2>/dev/null | tar -tf - 2>/dev/null \
            | sed -n 's#^snapshots/\([0-9][0-9]*\)/\1$#\1#p' | head -1)
        if [ "$bank" != "$named" ]; then
            echo "WARNING: $archive holds bank ${bank:-unknown}, not slot $named; removing it and starting from the full snapshot"
            rm -f "$archive"
        fi
    done
}

restore_solana_snapshot() {
    bash /opt/assets/common/blockchain-snapshots.sh "$LEDGER" || return 1
    # The fixes below apply to the restored files before the first start only.
    if [ ! -f "$LEDGER.snapshot-restored" ] || [ -f /data/data/init-completed ]; then
        return 0
    fi
    remove_mismatched_incremental
    # The snapshot set includes genesis.tar.bz2. Agave fetches genesis only
    # when that archive is absent, and unpacks genesis.bin only after its own
    # fetch, so with the archive alone it retries "Failed to load genesis
    # config" forever. Remove it so the validator downloads genesis and checks
    # it against the expected genesis hash, as on any fresh node.
    if [ ! -f "$LEDGER/genesis.bin" ]; then
        rm -f "$LEDGER/genesis.tar.bz2"
    fi
    # Partial files left by retried S3 downloads (<archive>.<random suffix>)
    rm -f "$LEDGER"/snapshot-*.tar.zst.* "$LEDGER"/incremental-snapshot-*.tar.zst.*
}

if [ "$SNAPSHOT_ENABLED" = "true" ] && [ "${SNAPSHOT_PROVIDER:-}" = "blockchain-snapshots" ]; then
    if ! restore_solana_snapshot; then
        echo "ERROR: snapshot restore failed; not starting the node. Reboot the instance to retry."
        exit 1
    fi
fi

# Helper the client configuration scripts call at EVERY service start (not
# once at setup): after a restore from Blockchain Snapshots on AWS, the node
# starts from the restored archives instead of fetching a newer snapshot from
# peers, until the first start completes (init-completed exists).
#   snapshot-fetch.sh agave          prints --no-snapshot-fetch, or nothing
#   snapshot-fetch.sh frankendancer  prints false (snapshot_fetch in the TOML), or true
cat > /home/bcuser/bin/snapshot-fetch.sh <<'HELPER_EOF'
#!/bin/bash
# Written by blueprints/solana/user-data/node.sh.
restored=false
if [ -f /data/data/ledger.snapshot-restored ] && [ ! -f /data/data/init-completed ]; then
    restored=true
fi
case "${1:-}" in
    agave)
        if [ "$restored" = true ]; then echo "--no-snapshot-fetch"; fi
        ;;
    frankendancer)
        if [ "$restored" = true ]; then echo "false"; else echo "true"; fi
        ;;
    *)
        echo "usage: snapshot-fetch.sh agave|frankendancer" >&2
        exit 1
        ;;
esac
HELPER_EOF
chmod 755 /home/bcuser/bin/snapshot-fetch.sh
chown bcuser:bcuser /home/bcuser/bin/snapshot-fetch.sh

# Copy configuration script to bcuser bin
CONFIG_SCRIPT="/opt/blueprints/configurations/${CLIENT_CONFIG}"
if [ ! -f "$CONFIG_SCRIPT" ]; then
    echo "ERROR: Configuration script not found: $CONFIG_SCRIPT"
    echo "Available configurations:"
    ls -la /opt/blueprints/configurations/ || echo "Configurations directory not found"
    exit 1
fi

cp "$CONFIG_SCRIPT" /home/bcuser/bin/node-service.sh
chmod +x /home/bcuser/bin/node-service.sh
chown bcuser:bcuser /home/bcuser/bin/node-service.sh
echo "Configuration script installed: $CLIENT_CONFIG"

# Create systemd service for the node
# Service configuration differs by client type:
#   - Agave: runs as bcuser, LimitMEMLOCK=2000000000
#   - Frankendancer: runs as root (fdctl needs CAP_SYS_ADMIN for AF_XDP, drops to bcuser via TOML user field), LimitMEMLOCK=infinity
case "$CLIENT_TYPE" in
    frankendancer)
        cat > /etc/systemd/system/node.service <<EOF
[Unit]
Description=Solana Frankendancer Validator Node
After=network.target
StartLimitIntervalSec=0

[Service]
Type=simple
Restart=always
RestartSec=10
LimitNOFILE=1000000
LimitMEMLOCK=infinity
LogRateLimitIntervalSec=0
Environment="PATH=/bin:/usr/bin:/home/bcuser/bin"
EnvironmentFile=/etc/cdk_environment
ExecStart=/home/bcuser/bin/node-service.sh

[Install]
WantedBy=multi-user.target
EOF
        ;;
    agave)
        cat > /etc/systemd/system/node.service <<EOF
[Unit]
Description=Solana Agave Validator Node
After=network.target
StartLimitIntervalSec=0

[Service]
Type=simple
Restart=always
RestartSec=10
User=bcuser
# Agave 4.2+ requires CAP_NET_ADMIN and CAP_NET_RAW for its networking stack
# (earlier 4.0.x/4.1.x did not). Grant just these two to the non-root bcuser
# process via ambient capabilities; the validator uses them at startup to set
# up sockets and then drops them.
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_RAW
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_RAW
LimitNOFILE=1000000
LimitMEMLOCK=2000000000
LogRateLimitIntervalSec=0
Environment="PATH=/bin:/usr/bin:/home/bcuser/bin"
EnvironmentFile=/etc/cdk_environment
ExecStart=/home/bcuser/bin/node-service.sh

[Install]
WantedBy=multi-user.target
EOF
        ;;
esac

# Enable and start the node service
systemctl daemon-reload
systemctl enable node.service
systemctl start node.service

echo "Solana node service started"

# Set up CloudWatch monitoring
echo "Setting up CloudWatch monitoring..."
/opt/blueprints/user-data/common/configure-monitoring.sh

# Mark setup as complete (the validator itself writes
# /data/data/init-completed once it has caught up)
touch /data/init-completed

echo "Solana node setup completed successfully"
