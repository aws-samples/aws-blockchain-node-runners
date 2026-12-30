// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import * as fs from 'fs';
import * as path from 'path';
import { describeWithBash, runBash } from '../assets/shell-test-helpers';

/**
 * Behaviour tests for the Base sync checker: c1_blocks_behind is the distance to
 * op-node's unsafe head and must never be a false 0 when that reference is unknown.
 */
const BASE_SCRIPT = path.join(__dirname, '../../../blueprints/base/user-data/syncchecker.sh');

describeWithBash('base syncchecker compute_blocks_behind', () => {
    const src = fs.readFileSync(BASE_SCRIPT, 'utf-8');
    const start = src.indexOf('# BEGIN blocks-behind');
    const fn = start >= 0 ? src.slice(start, src.indexOf('# END blocks-behind')) : '';

    // Args: EL block (dec, empty if unreadable), "true" if eth_syncing returned an
    // object, op-node unsafe_l2 number (dec, empty or 0 if unreadable).
    function behind(el: string, syncing: string, unsafe: string): string {
        expect(fn).not.toBe('');
        const r = runBash(`${fn}\ncompute_blocks_behind "$EL" "$SYN" "$UNSAFE"`, { EL: el, SYN: syncing, UNSAFE: unsafe });
        expect(r.status).toBe(0);
        return r.stdout.trim();
    }

    it('reports the gap to the op-node head', () => {
        expect(behind('73150663', 'false', '74200000')).toBe('1049337');
    });

    it('reports 0 when the execution client is at the op-node head', () => {
        expect(behind('74200000', 'false', '74200000')).toBe('0');
        expect(behind('74200001', 'false', '74200000')).toBe('0');
    });

    it('does not report 0 when op-node does not answer (the 19 Dec smoke case)', () => {
        expect(behind('73150663', 'false', '')).toBe('unknown');
        expect(behind('73150663', 'false', '0')).toBe('unknown');
    });

    it('does not report 0 when the execution RPC failed', () => {
        expect(behind('', 'false', '74200000')).toBe('unknown');
    });

    it('does not report a clean 0 while eth_syncing returns an object', () => {
        expect(behind('74200000', 'true', '74200000')).toBe('unknown');
        expect(behind('74199990', 'true', '74200000')).toBe('10');
    });

    it('reports the full height when the execution client is at block 0', () => {
        expect(behind('0', 'true', '74200000')).toBe('74200000');
    });
});
