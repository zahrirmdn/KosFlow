import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AppError } from '../src/services/errors.js';
import {
  calculateGroupBalancesAndDebts,
  computeSplits,
  type DebtMemberInput,
} from '../src/services/expense.service.js';

describe('computeSplits', () => {
  it('membagi Equal Split pas tanpa sisa (Rp150.000 / 3)', () => {
    const result = computeSplits({
      splitMethod: 'equal',
      totalAmountIdr: 150_000,
      payerMemberId: 'member-a',
      participantMemberIds: ['member-a', 'member-b', 'member-c'],
    });

    assert.equal(result.personalShareIdr, 50_000);
    assert.deepEqual(result.splits, [
      { memberId: 'member-a', amountIdr: 50_000 },
      { memberId: 'member-b', amountIdr: 50_000 },
      { memberId: 'member-c', amountIdr: 50_000 },
    ]);
    const total = result.splits.reduce((acc, s) => acc + s.amountIdr, 0);
    assert.equal(total, 150_000);
  });

  it('membebankan sisa pembulatan Equal Split (Rp20.000 / 3 -> sisa Rp2) ke pentalang', () => {
    const result = computeSplits({
      splitMethod: 'equal',
      totalAmountIdr: 20_000,
      payerMemberId: 'member-a',
      participantMemberIds: ['member-b', 'member-a', 'member-c'],
    });

    assert.equal(result.personalShareIdr, 6_668);
    assert.deepEqual(result.splits, [
      { memberId: 'member-b', amountIdr: 6_666 },
      { memberId: 'member-a', amountIdr: 6_668 },
      { memberId: 'member-c', amountIdr: 6_666 },
    ]);
    const total = result.splits.reduce((acc, s) => acc + s.amountIdr, 0);
    assert.equal(total, 20_000);
  });

  it('menerima Exact Amount yang jumlahnya tepat sama dengan total', () => {
    const result = computeSplits({
      splitMethod: 'exact',
      totalAmountIdr: 100_000,
      payerMemberId: 'member-a',
      exactAllocations: [
        { memberId: 'member-a', amountIdr: 45_000 },
        { memberId: 'member-b', amountIdr: 35_000 },
        { memberId: 'member-c', amountIdr: 20_000 },
      ],
    });

    assert.equal(result.personalShareIdr, 45_000);
    assert.equal(
      result.splits.reduce((acc, s) => acc + s.amountIdr, 0),
      100_000
    );
  });

  it('melempar AppError SplitSumMismatch jika Exact Amount tidak sama dengan total', () => {
    assert.throws(
      () =>
        computeSplits({
          splitMethod: 'exact',
          totalAmountIdr: 100_000,
          payerMemberId: 'member-a',
          exactAllocations: [
            { memberId: 'member-a', amountIdr: 40_000 },
            { memberId: 'member-b', amountIdr: 40_000 },
            { memberId: 'member-c', amountIdr: 15_000 },
          ],
        }),
      (err: unknown) => {
        assert(err instanceof AppError);
        assert.equal(err.statusCode, 400);
        assert.equal(err.code, 'SplitSumMismatch');
        return true;
      }
    );
  });

  it('menolak peserta duplikat pada Equal Split', () => {
    assert.throws(
      () =>
        computeSplits({
          splitMethod: 'equal',
          totalAmountIdr: 50_000,
          payerMemberId: 'member-a',
          participantMemberIds: ['member-a', 'member-a'],
        }),
      (err: unknown) => err instanceof AppError && err.code === 'DuplicateParticipants'
    );
  });
});

describe('getSimplifiedGroupDebts (calculateGroupBalancesAndDebts)', () => {
  const mkMember = (id: string, displayName: string): DebtMemberInput => ({
    id,
    userId: `user-${id}`,
    displayName,
    isGuest: false,
    isActive: true,
  });

  it('menyederhanakan utang berantai 3 anggota (A -> B Rp50.000, B -> C Rp50.000) menjadi 1 transfer dan zero-sum', () => {
    const members = [
      mkMember('a', 'Andi'),
      mkMember('b', 'Budi'),
      mkMember('c', 'Cici'),
    ];

    // Budi menalangi Andi 50k; Cici menalangi Budi 50k
    const splits = [
      { creditorMemberId: 'b', debtorMemberId: 'a', owedAmountIdr: 50_000 },
      { creditorMemberId: 'c', debtorMemberId: 'b', owedAmountIdr: 50_000 },
    ];

    const result = calculateGroupBalancesAndDebts('group-1', members, splits, []);

    const sumNet = result.memberBalances.reduce((acc, m) => acc + m.netBalanceIdr, 0);
    assert.equal(sumNet, 0);

    assert.deepEqual(
      result.memberBalances.map((m) => ({ id: m.memberId, net: m.netBalanceIdr })),
      [
        { id: 'a', net: -50_000 },
        { id: 'b', net: 0 },
        { id: 'c', net: 50_000 },
      ]
    );

    assert.equal(result.simplifiedDebts.length, 1);
    assert.deepEqual(result.simplifiedDebts[0], {
      fromMemberId: 'a',
      fromDisplayName: 'Andi',
      toMemberId: 'c',
      toDisplayName: 'Cici',
      amountIdr: 50_000,
    });
  });

  it('menyederhanakan skenario 4 anggota dengan utang berantai + pelunasan terkonfirmasi dan melunaskan seluruh saldo (zero-sum)', () => {
    const members = [
      mkMember('a', 'Andi'),
      mkMember('b', 'Budi'),
      mkMember('c', 'Cici'),
      mkMember('d', 'Dina'),
    ];

    // Andi talangi Wi-Fi Rp120.000 (B, C, D masing-masing utang Rp30.000 ke A)
    // Budi talangi Galon Rp40.000 (C, D masing-masing utang Rp10.000 ke B)
    // Cici talangi Listrik Rp80.000 (D utang Rp40.000 ke C)
    const splits = [
      { creditorMemberId: 'a', debtorMemberId: 'b', owedAmountIdr: 30_000 },
      { creditorMemberId: 'a', debtorMemberId: 'c', owedAmountIdr: 30_000 },
      { creditorMemberId: 'a', debtorMemberId: 'd', owedAmountIdr: 30_000 },
      { creditorMemberId: 'b', debtorMemberId: 'c', owedAmountIdr: 10_000 },
      { creditorMemberId: 'b', debtorMemberId: 'd', owedAmountIdr: 10_000 },
      { creditorMemberId: 'c', debtorMemberId: 'd', owedAmountIdr: 40_000 },
    ];

    // Dina sudah melunasi sebagian Rp20.000 ke Andi (confirmed)
    const confirmedSettlements = [
      { fromMemberId: 'd', toMemberId: 'a', amountIdr: 20_000 },
    ];

    const result = calculateGroupBalancesAndDebts(
      'group-2',
      members,
      splits,
      confirmedSettlements
    );

    // Cek net balance eksak:
    // A: +90.000 - 20.000 = +70.000
    // B: -30.000 + 20.000 = -10.000
    // C: -30.000 - 10.000 + 40.000 = 0
    // D: -30.000 - 10.000 - 40.000 + 20.000 = -60.000
    const netById = new Map(result.memberBalances.map((m) => [m.memberId, m.netBalanceIdr]));
    assert.equal(netById.get('a'), 70_000);
    assert.equal(netById.get('b'), -10_000);
    assert.equal(netById.get('c'), 0);
    assert.equal(netById.get('d'), -60_000);

    // Invarian zero-sum
    const totalNet = result.memberBalances.reduce((acc, m) => acc + m.netBalanceIdr, 0);
    assert.equal(totalNet, 0);

    // Dari 6 edge utang awal, tersederhanakan menjadi 2 transfer saja (<= N - 1)
    assert.equal(result.simplifiedDebts.length, 2);

    // Simulasikan seluruh transfer simplified -> semua net balance wajib menjadi tepat Rp0
    const simulated = new Map(netById);
    for (const transfer of result.simplifiedDebts) {
      assert(transfer.amountIdr > 0);
      simulated.set(transfer.fromMemberId, (simulated.get(transfer.fromMemberId) ?? 0) + transfer.amountIdr);
      simulated.set(transfer.toMemberId, (simulated.get(transfer.toMemberId) ?? 0) - transfer.amountIdr);
    }

    for (const m of members) {
      assert.equal(simulated.get(m.id), 0, `Saldo akhir ${m.displayName} harus 0`);
    }
  });
});
