import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { parsePaymentAccountInfo } from '../src/lib/payment-account.js';
import { AppError } from '../src/services/errors.js';
import { computeItemizedSplits } from '../src/services/expense.service.js';

describe('Fase 4 (v2.1) Itemized Split Computation', () => {
  it('membebankan item khusus 100% ke peserta terkait dan membagi sisa pool secara merata tanpa menagih peserta lain atas item khusus', () => {
    // Total Rp120.000:
    // - Item bersama: Ayam Bakar Rp60.000 + Minum Rp30.000 = Rp90.000 -> dibagi 3 = Rp30.000/orang
    // - Item khusus Budi: Rokok/Kopi Rp30.000 -> 100% ke Budi
    // Ekspektasi: Zahri (pentalang) Rp30.000, Budi Rp60.000, Citra Rp30.000; Total = Rp120.000
    const result = computeItemizedSplits({
      totalAmountIdr: 120_000,
      payerMemberId: 'zahri',
      participantMemberIds: ['zahri', 'budi', 'citra'],
      items: [
        {
          name: 'Ayam Bakar Paket',
          quantity: 3,
          unitPriceIdr: 20_000,
          subtotalIdr: 60_000,
          assignedMemberId: null,
        },
        {
          name: 'Es Teh',
          quantity: 3,
          unitPriceIdr: 10_000,
          subtotalIdr: 30_000,
          assignedMemberId: null,
        },
        {
          name: 'Kopi Susu Khusus',
          quantity: 1,
          unitPriceIdr: 30_000,
          subtotalIdr: 30_000,
          assignedMemberId: 'budi',
        },
      ],
    });

    const byMember = new Map(result.splits.map((s) => [s.memberId, s.amountIdr]));
    assert.equal(byMember.get('zahri'), 30_000);
    assert.equal(byMember.get('budi'), 60_000);
    assert.equal(byMember.get('citra'), 30_000);
    assert.equal(result.personalShareIdr, 30_000);

    const totalSum = result.splits.reduce((acc, s) => acc + s.amountIdr, 0);
    assert.equal(totalSum, 120_000);
  });

  it('menghitung item khusus milik pentalang ke personalShareIdr serta membebankan sisa pembulatan Rp1–Rp2 ke pentalang', () => {
    // Total Rp50.000 across 3 members:
    // - Item khusus Zahri (pentalang): Rp10.000
    // - Shared pool: Rp40.000 / 3 = 13.333, remainder Rp1 -> Zahri Rp13.334 + 10.000 = Rp23.334
    // - Budi Rp13.333, Citra Rp13.333
    const result = computeItemizedSplits({
      totalAmountIdr: 50_000,
      payerMemberId: 'zahri',
      participantMemberIds: ['zahri', 'budi', 'citra'],
      items: [
        {
          name: 'Menu Bersama',
          quantity: 1,
          unitPriceIdr: 40_000,
          subtotalIdr: 40_000,
          assignedMemberId: null,
        },
        {
          name: 'Dessert Pribadi Zahri',
          quantity: 1,
          unitPriceIdr: 10_000,
          subtotalIdr: 10_000,
          assignedMemberId: 'zahri',
        },
      ],
    });

    const byMember = new Map(result.splits.map((s) => [s.memberId, s.amountIdr]));
    assert.equal(byMember.get('zahri'), 23_334);
    assert.equal(byMember.get('budi'), 13_333);
    assert.equal(byMember.get('citra'), 13_333);
    assert.equal(result.personalShareIdr, 23_334);

    const totalSum = result.splits.reduce((acc, s) => acc + s.amountIdr, 0);
    assert.equal(totalSum, 50_000);
  });

  it('menolak jika jumlah item khusus melebihi totalAmountIdr', () => {
    assert.throws(
      () =>
        computeItemizedSplits({
          totalAmountIdr: 50_000,
          payerMemberId: 'zahri',
          participantMemberIds: ['zahri', 'budi'],
          items: [
            {
              name: 'Item Mahal',
              quantity: 1,
              unitPriceIdr: 60_000,
              subtotalIdr: 60_000,
              assignedMemberId: 'budi',
            },
          ],
        }),
      (err: unknown) => {
        assert.ok(err instanceof AppError);
        assert.equal(err.statusCode, 400);
        assert.equal(err.code, 'AssignedItemsExceedTotal');
        return true;
      }
    );
  });

  it('mem-parsing string rekening tujuan transfer ke bankName, accountNumber, dan accountHolder', () => {
    const bca = parsePaymentAccountInfo('BCA 1234567890 a.n. Zahri Ramadhan');
    assert.equal(bca.bankName, 'BCA');
    assert.equal(bca.accountNumber, '1234567890');
    assert.equal(bca.accountHolder, 'Zahri Ramadhan');

    const empty = parsePaymentAccountInfo('   ');
    assert.equal(empty.rawText, null);
    assert.equal(empty.accountNumber, null);
  });
});
