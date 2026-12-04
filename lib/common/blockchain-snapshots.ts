// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/**
 * CDK side of SNAPSHOT_PROVIDER=blockchain-snapshots (Blockchain Snapshots on
 * AWS, https://awslabs.github.io/blockchain-snapshots/). The instance side is
 * assets/common/blockchain-snapshots.sh.
 *
 * The snapshot buckets are reachable only through an Amazon S3 gateway VPC
 * endpoint. The endpoint is a prerequisite the stack neither creates nor
 * checks at synth: blockchain-snapshots.sh checks the bucket at boot and
 * names the endpoint in its error.
 */

import * as iam from "aws-cdk-lib/aws-iam";
import { BlockchainSnapshotsBucketPrefix } from "../interfaces";

/**
 * Grant read access to this Region's snapshot bucket: ListBucket for the
 * catalog and size checks, GetObject for the snapshot data.
 */
export function grantBlockchainSnapshotsRead(role: iam.IRole, region: string): void {
    const bucketArn = `arn:aws:s3:::${BlockchainSnapshotsBucketPrefix}${region}`;
    role.addToPrincipalPolicy(new iam.PolicyStatement({
        effect: iam.Effect.ALLOW,
        actions: ["s3:ListBucket"],
        resources: [bucketArn],
    }));
    role.addToPrincipalPolicy(new iam.PolicyStatement({
        effect: iam.Effect.ALLOW,
        actions: ["s3:GetObject"],
        resources: [`${bucketArn}/*`],
    }));
}
