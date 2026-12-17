// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import * as fs from 'fs';
import * as path from 'path';
import { describeWithBash, runBash } from '../assets/shell-test-helpers';

/**
 * Behaviour tests for the Ethereum sync checker: c1_blocks_behind must be the
 * distance to the chain head seen by the consensus client, and must never be a
 * false 0 when that head is unknown.
 */
const ETH_SCRIPT = path.join(__dirname, '../../../blueprints/ethereum/user-data/syncchecker.sh');

describeWithBash('ethereum syncchecker compute_blocks_behind', () => {
    // Extract the function between its markers so the script itself is not run.
    const src = fs.readFileSync(ETH_SCRIPT, 'utf-8');
    const fn = src.slice(src.indexOf('# BEGIN blocks-behind'), src.indexOf('# END blocks-behind'));

    const syncing = (o: object = {}) => JSON.stringify({
        data: { head_slot: '14000000', is_syncing: false, is_optimistic: false, el_offline: false, sync_distance: '0', ...o },
    });
    const head = (block: string | null, optimistic = false) => JSON.stringify({
        execution_optimistic: optimistic,
        data: { message: { body: block === null ? {} : { execution_payload: { block_number: block } } } },
    });

    function behind(elBlock: string, elSyncing: string, cl: string, hd: string): string {
        const r = runBash(`${fn}\ncompute_blocks_behind "$EL" "$ELS" "$CL" "$HD"`, { EL: elBlock, ELS: elSyncing, CL: cl, HD: hd });
        expect(r.status).toBe(0);
        return r.stdout.trim();
    }

    it('reports the real gap when the execution client says it is synced but is behind (Reth restored from a snapshot)', () => {
        expect(behind('26549593', 'false', syncing(), head('26555600'))).toBe('6007');
    });

    it('reports 0 when the execution client is at the head and everything is healthy', () => {
        expect(behind('26555600', 'false', syncing(), head('26555600'))).toBe('0');
    });

    it('does not report 0 while the consensus client is not up (empty reply)', () => {
        expect(behind('100', 'false', '', '')).toBe('unknown');
    });

    it('does not report 0 while the consensus head slot is 0', () => {
        expect(behind('100', 'false', syncing({ head_slot: '0' }), head('100'))).toBe('unknown');
    });

    it('does not report 0 when the consensus head has no execution payload number', () => {
        expect(behind('100', 'false', syncing(), head(null))).toBe('unknown');
    });

    it('does not report 0 while the consensus head is optimistic', () => {
        expect(behind('100', 'false', syncing({ is_optimistic: true }), head('100'))).toBe('unknown');
        expect(behind('100', 'false', syncing(), head('100', true))).toBe('unknown');
    });

    it('does not report 0 while the consensus client is still syncing', () => {
        expect(behind('100', 'false', syncing({ is_syncing: true }), head('100'))).toBe('unknown');
    });

    it('does not report 0 while eth_syncing returns an object', () => {
        expect(behind('100', 'true', syncing(), head('100'))).toBe('unknown');
    });

    it('still shows the gap while optimistic or syncing', () => {
        expect(behind('90', 'true', syncing({ is_optimistic: true }), head('100', true))).toBe('10');
    });

    it('does not report 0 when the execution RPC failed', () => {
        expect(behind('', 'false', syncing(), head('100'))).toBe('unknown');
    });

    it('does not report 0 on garbage input', () => {
        expect(behind('100', 'false', '<html>502</html>', 'not json')).toBe('unknown');
    });
});
