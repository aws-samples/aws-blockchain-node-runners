# Blockchain Snapshots on AWS

[Blockchain Snapshots on AWS](https://awslabs.github.io/blockchain-snapshots/) publishes current snapshots of several blockchains in Amazon S3, in a few AWS Regions. With `SNAPSHOT_PROVIDER="blockchain-snapshots"`, a supported blueprint restores its node from the latest snapshot at first boot instead of syncing from genesis.

You don't choose the snapshot. Each blueprint configuration maps its `BC_NETWORK` to a snapshot ID, and the tool resolves that ID to the newest snapshot in your Region's catalog when the instance boots.

Blockchain Snapshots on AWS is not an AWS service and carries no availability, freshness or correctness guarantee. For the supported Regions, restore times, snapshot sizes, how a restore works and the tool's security model, see the [upstream documentation](https://awslabs.github.io/blockchain-snapshots/).

## Supported Blueprints

| Blueprint | `CLIENT_CONFIG` | `BC_NETWORK` | Snapshot ID | What is restored |
|-----------|-----------------|--------------|-------------|------------------|
| Ethereum | `geth-<version>-lighthouse-<version>-full.yml` | `mainnet` | `ethereum-mainnet-geth` | Geth database (`/data/execution/geth`) |
| Ethereum | `geth-<version>-lighthouse-<version>-full.yml` | `hoodi` | `ethereum-hoodi-geth` | Geth database (`/data/execution/geth`) |
| Ethereum | `nethermind-<version>-teku-<version>-full.yml` | `mainnet` | `ethereum-mainnet-nethermind` | Nethermind database (`/data/execution/nethermind_db`) |
| Ethereum | `reth-<version>-lighthouse-<version>-full.yml` | `mainnet` | `ethereum-mainnet-reth` | Reth data directory (`/data/execution`) |
| Solana | `agave-<version>-rpc-*.sh`, `frankendancer-<version>-rpc-*.sh` | `mainnet-beta` | `solana-mainnet-agave` | Snapshot archives (`/data/data/ledger`) |

Other configurations, networks and Regions have no snapshot, and synthesis rejects them with the list of supported combinations. Geth and Reth snapshots hold no block bodies and receipts before the Merge, so RPC calls for older blocks return nothing. A snapshot can be made by an older client version than the one the configuration pins.


## Prerequisites

1. **A snapshot Region.** Set `AWS_REGION` to a Region listed in the [upstream documentation](https://awslabs.github.io/blockchain-snapshots/). Synthesis fails in any other Region.
2. **An Amazon S3 gateway VPC endpoint** in the VPC you deploy into, associated with the route table of the instance's subnet (for ha-nodes, every public subnet). The snapshot buckets are reachable only through one, and the stack does not create it. The stack does not check it at synthesis either: the instance checks the bucket at boot, and the restore stops with an error that names the missing S3 gateway endpoint (see [Troubleshooting](/docs/guides/troubleshooting#blockchain-snapshots-on-aws-restore-failed)). If the endpoint has a custom policy, it must allow `s3:ListBucket` and `s3:GetObject` on `blockchain-snapshots-<region>`.
3. **Free space.** Size the data volume for the extracted snapshot, plus other data and growth. The tool checks free space before it writes. `SNAPSHOT_STAGING_VOL_SIZE` must be `0`.

## Configuration

Add to `.env`:

```bash
SNAPSHOT_ENABLED="true"
SNAPSHOT_PROVIDER="blockchain-snapshots"
```

The supported samples carry these lines commented out. Without `SNAPSHOT_PROVIDER` (or with `"blueprint"`), `SNAPSHOT_ENABLED` keeps its existing meaning. See [Configuration Reference](/docs/guides/configuration-reference).

## Updating the Pinned Tool Version

The tool has no releases, so `assets/common/blockchain-snapshots.sh` pins a commit (`BLOCKCHAIN_SNAPSHOTS_COMMIT`) and verifies it after checkout. A maintainer updates the pin on a branch:

1. Review the upstream diff between the pinned commit and the new one, especially `dist/snapshot.sh`, `dist/snapshot-catalog.py` and `dist/regions.json`.
2. Update the pin, and update `BlockchainSnapshotsRegions` in `lib/interfaces/constants.ts` (the only place the Region list lives) if `dist/regions.json` changed. Add new snapshot IDs to the blueprint mappings.
3. Smoke test: deploy one supported configuration in a test account and confirm the restore and sync.

A unit test checks that the pin is a full 40-character commit and that the Region list exists only in `constants.ts`.

## Adding Snapshots to a Blueprint

Add a `blockchainSnapshots` object to each configuration in the blueprint's `package.json` that matches a snapshot (same client and node type; a full-node snapshot can't seed an archive node). It maps `BC_NETWORK` to a snapshot ID from the upstream catalog:

```json
{ "name": "geth-<version>-lighthouse-<version>-full.yml", "blockchainSnapshots": { "mainnet": "ethereum-mainnet-geth" } }
```

Then call the helper from the blueprint's `node.sh` before it starts `node.service`, with a subdirectory of the data volume (not a mount point) that matches the snapshot's layout:

```bash
if [ "$SNAPSHOT_ENABLED" = "true" ] && [ "$SNAPSHOT_PROVIDER" = "blockchain-snapshots" ]; then
    bash /opt/assets/common/blockchain-snapshots.sh /data/<client-database-dir>
fi
```

## See Also

- [Upstream documentation](https://awslabs.github.io/blockchain-snapshots/): Regions, catalog, restore times, security
- [Configuration Reference](/docs/guides/configuration-reference): `SNAPSHOT_ENABLED` and `SNAPSHOT_PROVIDER`
- [Troubleshooting](/docs/guides/troubleshooting#blockchain-snapshots-on-aws-restore-failed): synthesis and restore errors
