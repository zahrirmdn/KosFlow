import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { formatTransactionsCsv, sanitizeCsvCell } from '../src/lib/csv.js';
import {
  getBillingCycleRange,
  resolveCurrentCycleMonthKey,
} from '../src/lib/date-cycle.js';
import { createR2PresignedPutUrl } from '../src/lib/r2-presign.js';
import { assertAccountDeletable } from '../src/services/account.service.js';
import { AppError } from '../src/services/errors.js';

describe('Fase 3 (v2.0) Custom Payday Cycle Range', () => {
  it('computes standard calendar month range when paydayDay is 1', () => {
    const range = getBillingCycleRange('2026-02', 1);
    assert.equal(range.periodMonth, '2026-02');
    assert.equal(range.start.toISOString(), new Date('2026-02-01T00:00:00+07:00').toISOString());
    assert.equal(range.end.toISOString(), new Date('2026-03-01T00:00:00+07:00').toISOString());
  });

  it('computes cross-month and year rollover cycle for paydayDay = 25', () => {
    const range = getBillingCycleRange('2026-12', 25);
    assert.equal(range.start.toISOString(), new Date('2026-12-25T00:00:00+07:00').toISOString());
    assert.equal(range.end.toISOString(), new Date('2027-01-25T00:00:00+07:00').toISOString());
  });

  it('clamps paydayDay safely against short February months if edge value provided', () => {
    const nonLeap = getBillingCycleRange('2026-01', 30);
    assert.equal(nonLeap.start.toISOString(), new Date('2026-01-30T00:00:00+07:00').toISOString());
    assert.equal(nonLeap.end.toISOString(), new Date('2026-02-28T00:00:00+07:00').toISOString());

    const leap = getBillingCycleRange('2024-01', 30);
    assert.equal(leap.end.toISOString(), new Date('2024-02-29T00:00:00+07:00').toISOString());
  });

  it('resolves active cycle month key accurately before vs on/after payday in WIB', () => {
    const beforePayday = new Date('2026-12-10T10:00:00+07:00');
    assert.equal(resolveCurrentCycleMonthKey(25, beforePayday), '2026-11');

    const onPayday = new Date('2026-12-25T08:00:00+07:00');
    assert.equal(resolveCurrentCycleMonthKey(25, onPayday), '2026-12');
  });
});

describe('Fase 3 (v2.0) CSV Sanitization & Export', () => {
  it('neutralizes spreadsheet formula prefixes (=, +, -, @, tab, CR)', () => {
    assert.equal(sanitizeCsvCell('=CMD("calc")'), `"'=CMD(""calc"")"`);
    assert.equal(sanitizeCsvCell('+1000'), `'+1000`);
    assert.equal(sanitizeCsvCell('-500'), `'-500`);
    assert.equal(sanitizeCsvCell('@SUM(A1:A2)'), `'@SUM(A1:A2)`);
    assert.equal(sanitizeCsvCell('Makan, Siang'), '"Makan, Siang"');
  });

  it('formats transaction rows with expected header and safe cells', () => {
    const csv = formatTransactionsCsv([
      {
        date: '2026-12-09',
        type: 'expense',
        category: 'Makan & Minum',
        wallet: 'BCA Utama',
        totalAmountIdr: 45000,
        personalShareIdr: 22500,
        note: '=1+1',
      },
    ]);

    const lines = csv.split('\n');
    assert.equal(lines[0], 'date,type,category,wallet,total_amount_idr,personal_share_idr,note');
    assert.equal(
      lines[1],
      "2026-12-09,expense,Makan & Minum,BCA Utama,45000,22500,'=1+1"
    );
  });
});

describe('Fase 3 (v2.0) Account Deletion Conflict Guard & R2 Presign', () => {
  it('blocks deletion with 409 UnsettledGroupBalance when any active group balance != 0', () => {
    assert.throws(
      () =>
        assertAccountDeletable([
          { groupId: 'g1', groupName: 'Kos Melati', netBalanceIdr: 0 },
          { groupId: 'g2', groupName: 'Kos Mawar', netBalanceIdr: -75000 },
        ]),
      (err: unknown) => {
        assert.ok(err instanceof AppError);
        assert.equal(err.statusCode, 409);
        assert.equal(err.code, 'UnsettledGroupBalance');
        return true;
      }
    );
  });

  it('allows deletion when all active group balances are Rp0', () => {
    assert.doesNotThrow(() =>
      assertAccountDeletable([
        { groupId: 'g1', groupName: 'Kos Melati', netBalanceIdr: 0 },
      ])
    );
  });

  it('creates well-formed Cloudflare R2 SigV4 presigned PUT URL when configured', () => {
    const result = createR2PresignedPutUrl({
      config: {
        accountId: 'acc123',
        accessKeyId: 'key123',
        secretAccessKey: 'secret123',
        bucketName: 'kosflow-receipts',
        publicBaseUrl: 'https://cdn.kosflow.test/',
      },
      objectKey: 'receipts/user-1/sample.jpg',
      contentType: 'image/jpeg',
      expiresInSeconds: 300,
      now: new Date('2026-12-09T12:00:00Z'),
    });

    assert.ok(
      result.uploadUrl.startsWith(
        'https://acc123.r2.cloudflarestorage.com/kosflow-receipts/receipts/user-1/sample.jpg?'
      )
    );
    assert.ok(result.uploadUrl.includes('X-Amz-Algorithm=AWS4-HMAC-SHA256'));
    assert.ok(result.uploadUrl.includes('X-Amz-Signature='));
    assert.equal(result.publicUrl, 'https://cdn.kosflow.test/receipts/user-1/sample.jpg');
  });
});
