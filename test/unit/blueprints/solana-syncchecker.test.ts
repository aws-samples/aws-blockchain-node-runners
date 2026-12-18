// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { describeWithBash, runBash } from '../assets/shell-test-helpers';

/**
 * Behaviour tests for the Solana sync checker: it must not fail when
 * net-rules.service is present (a systemctl | grep -q pipe fails under
 * set -o pipefail) or missing.
 */
const SOL_SCRIPT = path.join(__dirname, '../../../blueprints/solana/user-data/syncchecker.sh');

describeWithBash('solana syncchecker with and without net-rules.service', () => {
    let tmp: string;

    beforeEach(() => {
        tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'sol-sync-'));
        fs.mkdirSync(path.join(tmp, 'bin'));
        fs.mkdirSync(path.join(tmp, 'data/data'), { recursive: true });
        fs.writeFileSync(path.join(tmp, 'data/data/init-completed'), '');
        const stub = (name: string, body: string) => {
            fs.writeFileSync(path.join(tmp, 'bin', name), `#!/bin/bash\n${body}\n`, { mode: 0o755 });
        };
        stub('curl', 'echo \'{"result":"ok"}\'');
        stub('aws', 'exit 0');
        // `list-unit-files` prints a long list, as the real one does, so grep -q
        // exits before systemctl finishes writing. `cat` follows NET_RULES_PRESENT.
        stub('systemctl', [
            'case "$1" in',
            '  list-unit-files) [ "$NET_RULES_PRESENT" = true ] && echo "net-rules.service enabled enabled"; yes "other.service static -" ;;',
            '  cat) [ "$NET_RULES_PRESENT" = true ] ;;',
            '  is-active) exit 3 ;;',
            '  *) echo "systemctl $*" >> "$TMP_DIR/calls.log" ;;',
            'esac',
        ].join('\n'));
    });

    afterEach(() => {
        fs.rmSync(tmp, { recursive: true, force: true });
    });

    function run(shaping: string, present: boolean) {
        return runBash(`bash ${SOL_SCRIPT}`, {
            PATH: `${path.join(tmp, 'bin')}:${process.env.PATH}`,
            DATA_VOL_1_MOUNT_PATH: path.join(tmp, 'data'),
            TRAFFIC_SHAPING_ENABLED: shaping,
            NET_RULES_PRESENT: String(present),
            TMP_DIR: tmp,
        });
    }

    it('exits 0 and starts traffic shaping when net-rules.service exists', () => {
        const r = run('true', true);
        expect(r.stdout).not.toContain('not found');
        expect(r.status).toBe(0);
        expect(fs.readFileSync(path.join(tmp, 'calls.log'), 'utf-8')).toContain('systemctl start net-rules.service');
    });

    it('exits 0 when traffic shaping is enabled but net-rules.service is missing', () => {
        const r = run('true', false);
        expect(r.status).toBe(0);
        expect(r.stdout).toContain('net-rules.service not found');
    });

    it('exits 0 when traffic shaping is disabled', () => {
        const r = run('false', false);
        expect(r.status).toBe(0);
        expect(r.stdout).toContain('Traffic shaping is not enabled');
    });
});
