// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import * as fs from 'fs';
import * as path from 'path';
import { describeWithBash, runBash } from '../assets/shell-test-helpers';

/**
 * Behaviour tests for the BNB sync checker (one script for BSC Geth and reth-bsc):
 * c1_blocks_behind must never be a false 0 when the node is behind or the
 * reference is unknown.
 */
const BNB_SCRIPT = path.join(__dirname, '../../../blueprints/bnb/user-data/syncchecker.sh');

describeWithBash('bnb syncchecker compute_blocks_behind', () => {
    const src = fs.readFileSync(BNB_SCRIPT, 'utf-8');
    const start = src.indexOf('# BEGIN blocks-behind');
    const fn = start >= 0 ? src.slice(start, src.indexOf('# END blocks-behind')) : '';
    const NOW = 1_800_000_000;

    // Args: EL block (dec, empty if unreadable), "true" if eth_syncing returned an
    // object, highestBlock (dec, empty if none), head timestamp (dec), now.
    function behind(el: string, syncing: string, highest: string, ts: string): string {
        expect(fn).not.toBe('');
        const r = runBash(`${fn}\ncompute_blocks_behind "$EL" "$SYN" "$HI" "$TS" "$NOW"`,
            { EL: el, SYN: syncing, HI: highest, TS: ts, NOW: String(NOW) });
        expect(r.status).toBe(0);
        return r.stdout.trim();
    }

    it('reports 0 when not syncing and the head block is fresh', () => {
        expect(behind('100', 'false', '', String(NOW - 2))).toBe('0');
    });

    it('does not report 0 when eth_syncing is false but the head block is old (restored data, catching up)', () => {
        expect(Number(behind('100', 'false', '', String(NOW - 3600)))).toBeGreaterThan(0);
    });

    it('does not report 0 when the head timestamp cannot be read', () => {
        expect(behind('100', 'false', '', '')).toBe('unknown');
        expect(behind('100', 'false', '', '0')).toBe('unknown');
    });

    it('does not report 0 at block 0', () => {
        expect(behind('0', 'false', '', String(NOW))).toBe('unknown');
    });

    it('does not report 0 when the block number cannot be read', () => {
        expect(behind('', 'false', '', String(NOW))).toBe('unknown');
    });

    it('uses highestBlock while syncing', () => {
        expect(behind('90', 'true', '100', String(NOW - 3600))).toBe('10');
    });

    it('does not report 0 while syncing without a usable highestBlock (state sync, head 0)', () => {
        expect(behind('0', 'true', '0', '0')).toBe('unknown');
        expect(behind('100', 'true', '100', String(NOW))).toBe('unknown');
        expect(behind('100', 'true', '', String(NOW))).toBe('unknown');
    });
});
