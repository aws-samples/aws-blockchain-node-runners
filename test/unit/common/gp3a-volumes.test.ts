// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import * as cdk from 'aws-cdk-lib';
import * as path from 'path';
import { Template } from 'aws-cdk-lib/assertions';
import { SingleNodeConstruct } from '../../../lib/common/single-node-construct';
import { HANodesConstruct } from '../../../lib/common/ha-nodes-construct';
import { ConfigurationLoader } from '../../../lib/core/configuration-loader';
import { DeploymentConfig, EnvironmentConfig } from '../../../lib/interfaces';

/**
 * DATA_VOL_{N}_TYPE="gp3a" (EBS General Purpose Adaptive SSD). aws-cdk-lib has
 * no gp3a volume type, so the constructs build gp3 and override VolumeType:
 * the template must say gp3a and keep the provisioned IOPS and throughput.
 * Uses the dummy blueprint samples.
 */
const BLUEPRINTS = path.join(__dirname, '../../../blueprints');
const USER_DATA_SCRIPT = path.join(__dirname, '../../../assets/common/user-data-ubuntu.sh');
const ACCOUNT = '123456789012';
const REGION = 'us-east-1';

describe('gp3a data volumes', () => {
    const loader = new ConfigurationLoader(BLUEPRINTS);
    const dummy = loader.loadProtocolConfig('dummy');

    function template(sample: string, mode: 'single' | 'ha', type: string): Template {
        const env = loader.loadEnvironmentConfig(path.join(BLUEPRINTS, 'dummy/samples', sample));
        const environment: EnvironmentConfig = {
            ...env,
            AWS_ACCOUNT_ID: ACCOUNT,
            AWS_REGION: REGION,
            DATA_VOLUMES: env.DATA_VOLUMES.map(v => ({ ...v, TYPE: loader.parseVolumeType(type) })),
        };
        const app = new cdk.App();
        const stack = new cdk.Stack(app, 'TestStack', { env: { account: ACCOUNT, region: REGION } });
        const deploymentConfig: DeploymentConfig = { protocol: dummy, environment };
        const props = { protocolConfig: dummy, deploymentConfig, userDataScriptPath: USER_DATA_SCRIPT };
        if (mode === 'single') {
            new SingleNodeConstruct(stack, 'Node', props);
        } else {
            new HANodesConstruct(stack, 'Nodes', props);
        }
        return Template.fromStack(stack);
    }

    it('parses gp3a from the .env', () => {
        expect(loader.parseVolumeType('gp3a')).toBe('gp3a');
    });

    it('single-node: creates a gp3a volume with the provisioned IOPS and throughput', () => {
        const env = loader.loadEnvironmentConfig(path.join(BLUEPRINTS, 'dummy/samples/.env-mainnet-single-node'));
        const volumes = template('.env-mainnet-single-node', 'single', 'gp3a')
            .findResources('AWS::EC2::Volume');
        const data = Object.values(volumes).map(v => v.Properties);
        expect(data).toHaveLength(env.DATA_VOLUMES.length);
        for (const props of data) {
            expect(props).toMatchObject({
                VolumeType: 'gp3a',
                Iops: env.DATA_VOLUMES[0].IOPS,
                Throughput: env.DATA_VOLUMES[0].THROUGHPUT,
                Encrypted: true,
            });
        }
    });

    it('ha-nodes: launch template data volumes are gp3a, the root volume stays gp3', () => {
        const env = loader.loadEnvironmentConfig(path.join(BLUEPRINTS, 'dummy/samples/.env-testnet-ha-nodes'));
        const lts = Object.values(template('.env-testnet-ha-nodes', 'ha', 'gp3a')
            .findResources('AWS::EC2::LaunchTemplate'));
        expect(lts).toHaveLength(1);
        const mappings = lts[0].Properties.LaunchTemplateData.BlockDeviceMappings;
        expect(mappings[0]).toMatchObject({ DeviceName: '/dev/sda1', Ebs: { VolumeType: 'gp3' } });
        const data = mappings.slice(1);
        expect(data).toHaveLength(env.DATA_VOLUMES.length);
        env.DATA_VOLUMES.forEach((v, i) => {
            expect(data[i].Ebs).toMatchObject({ VolumeType: 'gp3a', Iops: v.IOPS, Throughput: v.THROUGHPUT });
        });
    });

    it('gp3 stays gp3', () => {
        const volumes = template('.env-mainnet-single-node', 'single', 'gp3').findResources('AWS::EC2::Volume');
        for (const v of Object.values(volumes)) {
            expect(v.Properties.VolumeType).toBe('gp3');
        }
    });
});
