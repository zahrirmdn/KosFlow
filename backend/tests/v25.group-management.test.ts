import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AppError } from '../src/services/errors.js';
import {
  assertGroupAdminAccess,
  assertGroupDeletable,
  assertGroupMemberRemovable,
} from '../src/services/expense.service.js';

describe('v2.5 Admin Group Management & Group Deletion Guards', () => {
  it('mengizinkan admin aktif atau createdByUserId dan menolak non-Admin dengan 403 GroupAdminRequired', () => {
    assert.doesNotThrow(() => {
      assertGroupAdminAccess({
        callerMember: { isActive: true, role: 'admin' },
        callerUserId: 'user-admin',
        groupCreatedByUserId: 'user-other',
      });
    });

    assert.doesNotThrow(() => {
      assertGroupAdminAccess({
        callerMember: { isActive: true, role: 'member' },
        callerUserId: 'user-creator',
        groupCreatedByUserId: 'user-creator',
      });
    });

    assert.throws(
      () =>
        assertGroupAdminAccess({
          callerMember: { isActive: true, role: 'member' },
          callerUserId: 'user-regular',
          groupCreatedByUserId: 'user-creator',
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 403 && err.code === 'GroupAdminRequired'
    );

    assert.throws(
      () =>
        assertGroupAdminAccess({
          callerMember: { isActive: false, role: 'admin' },
          callerUserId: 'user-admin',
          groupCreatedByUserId: 'user-admin',
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 403
    );
  });

  it('mengizinkan hapus anggota saat saldo Rp0 tanpa settlement pending, dan menolak diri sendiri (400) atau saldo aktif (409)', () => {
    assert.doesNotThrow(() => {
      assertGroupMemberRemovable({
        isSelf: false,
        netBalanceIdr: 0,
        hasPendingSettlement: false,
      });
    });

    assert.throws(
      () =>
        assertGroupMemberRemovable({
          isSelf: true,
          netBalanceIdr: 0,
          hasPendingSettlement: false,
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 400 && err.code === 'CannotRemoveSelf'
    );

    assert.throws(
      () =>
        assertGroupMemberRemovable({
          isSelf: false,
          netBalanceIdr: -50_000,
          hasPendingSettlement: false,
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 409 && err.code === 'UnsettledGroupBalance'
    );

    assert.throws(
      () =>
        assertGroupMemberRemovable({
          isSelf: false,
          netBalanceIdr: 0,
          hasPendingSettlement: true,
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 409 && err.code === 'UnsettledGroupBalance'
    );
  });

  it('mengizinkan hapus grup saat seluruh saldo Rp0 & lunas, dan menolak 409 bila ada saldo/split/settlement pending', () => {
    assert.doesNotThrow(() => {
      assertGroupDeletable({
        memberBalances: [{ netBalanceIdr: 0 }, { netBalanceIdr: 0 }],
        hasUnpaidSplits: false,
        hasPendingSettlements: false,
      });
    });

    assert.throws(
      () =>
        assertGroupDeletable({
          memberBalances: [{ netBalanceIdr: 75_000 }, { netBalanceIdr: -75_000 }],
          hasUnpaidSplits: false,
          hasPendingSettlements: false,
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 409 && err.code === 'UnsettledGroupBalance'
    );

    assert.throws(
      () =>
        assertGroupDeletable({
          memberBalances: [{ netBalanceIdr: 0 }],
          hasUnpaidSplits: true,
          hasPendingSettlements: false,
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 409
    );

    assert.throws(
      () =>
        assertGroupDeletable({
          memberBalances: [{ netBalanceIdr: 0 }],
          hasUnpaidSplits: false,
          hasPendingSettlements: true,
        }),
      (err: unknown) => err instanceof AppError && err.statusCode === 409
    );
  });
});
