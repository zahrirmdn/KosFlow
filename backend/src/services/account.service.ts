import bcrypt from 'bcryptjs';
import { and, eq, isNotNull, isNull, ne } from 'drizzle-orm';
import { db } from '../db/index.js';
import {
  billPayments,
  categories,
  categoryBudgets,
  expenseSplits,
  financialGoals,
  goalContributions,
  groupMembers,
  groups,
  recurringBills,
  settlements,
  transactions,
  users,
  wallets,
} from '../db/schema.js';
import { AppError } from './errors.js';
import { getSimplifiedGroupDebts } from './expense.service.js';

export interface GroupBalanceCheckItem {
  groupId: string;
  groupName: string;
  netBalanceIdr: number;
}

/**
 * Pure validation helper: blocks account deletion if any active group has non-zero balance.
 */
export function assertAccountDeletable(balances: GroupBalanceCheckItem[]): void {
  const unsettled = balances.filter((item) => item.netBalanceIdr !== 0);
  if (unsettled.length > 0) {
    const summary = unsettled
      .map((item) => {
        const direction = item.netBalanceIdr > 0 ? 'piutang' : 'utang';
        const abs = Math.abs(item.netBalanceIdr);
        return `${item.groupName} (${direction} Rp${abs})`;
      })
      .join(', ');

    throw new AppError(
      409,
      'UnsettledGroupBalance',
      `Akun tidak dapat dihapus karena masih memiliki saldo belum lunas pada grup: ${summary}.`,
      { unsettledGroups: unsettled }
    );
  }
}

export async function getUserPaydayDay(userId: string): Promise<number> {
  const [user] = await db
    .select({ paydayDay: users.paydayDay })
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);

  const day = user?.paydayDay ?? 1;
  return Math.min(Math.max(day, 1), 28);
}

export async function getUserProfile(userId: string) {
  const [user] = await db
    .select()
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);

  if (!user) {
    throw new AppError(404, 'UserNotFound', 'Pengguna tidak ditemukan.');
  }

  return user;
}

export interface UpdateUserProfileInput {
  displayName?: string;
  phoneNumber?: string | null;
  avatarUrl?: string | null;
  paymentAccountInfo?: string | null;
  paydayDay?: number;
}

/**
 * Pure normalization helper for partial profile updates (`PATCH /api/v1/auth/me`).
 */
export function buildProfileUpdateFields(
  input: UpdateUserProfileInput,
  now: Date = new Date()
): Partial<typeof users.$inferInsert> {
  const updates: Partial<typeof users.$inferInsert> = {
    updatedAt: now,
  };

  if (input.displayName !== undefined) {
    updates.name = input.displayName.trim();
  }
  if (input.phoneNumber !== undefined) {
    const trimmed = input.phoneNumber?.trim() ?? '';
    updates.phoneNumber = trimmed.length > 0 ? trimmed : null;
  }
  if (input.avatarUrl !== undefined) {
    const trimmed = input.avatarUrl?.trim() ?? '';
    updates.avatarUrl = trimmed.length > 0 ? trimmed : null;
  }
  if (input.paymentAccountInfo !== undefined) {
    const trimmed = input.paymentAccountInfo?.trim() ?? '';
    updates.paymentAccountInfo = trimmed.length > 0 ? trimmed : null;
  }
  if (input.paydayDay !== undefined) {
    updates.paydayDay = Math.min(Math.max(Math.trunc(input.paydayDay), 1), 28);
  }

  return updates;
}

export async function updateUserProfile(
  userId: string,
  input: UpdateUserProfileInput
) {
  const updates = buildProfileUpdateFields(input);

  const [updated] = await db
    .update(users)
    .set(updates)
    .where(eq(users.id, userId))
    .returning();

  if (!updated) {
    throw new AppError(404, 'UserNotFound', 'Pengguna tidak ditemukan.');
  }

  return updated;
}

/**
 * Pure guard enforcing password presence (blocks Apple-only accounts) and current password match.
 */
export function assertPasswordChangeAllowed(
  userHasPassword: boolean,
  currentPasswordMatches: boolean
): void {
  if (!userHasPassword) {
    throw new AppError(
      400,
      'PasswordNotSet',
      'Akun yang login menggunakan Apple belum memiliki kata sandi email.'
    );
  }
  if (!currentPasswordMatches) {
    throw new AppError(401, 'InvalidCurrentPassword', 'Kata sandi saat ini tidak sesuai.');
  }
}

export async function changeUserPassword(
  userId: string,
  input: { currentPassword: string; newPassword: string }
): Promise<void> {
  const [user] = await db
    .select({
      id: users.id,
      passwordHash: users.passwordHash,
    })
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);

  if (!user) {
    throw new AppError(404, 'UserNotFound', 'Pengguna tidak ditemukan.');
  }

  if (!user.passwordHash) {
    assertPasswordChangeAllowed(false, false);
    return;
  }

  const matches = await bcrypt.compare(input.currentPassword, user.passwordHash);
  assertPasswordChangeAllowed(true, matches);

  const nextHash = await bcrypt.hash(input.newPassword, 12);
  await db
    .update(users)
    .set({
      passwordHash: nextHash,
      updatedAt: new Date(),
    })
    .where(eq(users.id, userId));
}

/**
 * Deletes a user account after ensuring all active group net balances equal Rp0.
 * Anonymizes historical group member entries to 'Mantan Anggota' and transfers/cleans restricted FKs.
 */
export async function deleteUserAccount(userId: string): Promise<{ deletedUserId: string }> {
  return db.transaction(async (tx) => {
    const [existingUser] = await tx
      .select({ id: users.id })
      .from(users)
      .where(eq(users.id, userId))
      .for('update')
      .limit(1);

    if (!existingUser) {
      throw new AppError(404, 'UserNotFound', 'Pengguna tidak ditemukan.');
    }

    const activeMemberships = await tx
      .select({
        memberId: groupMembers.id,
        groupId: groupMembers.groupId,
        groupName: groups.name,
      })
      .from(groupMembers)
      .innerJoin(groups, eq(groups.id, groupMembers.groupId))
      .where(
        and(
          eq(groupMembers.userId, userId),
          eq(groupMembers.isActive, true),
          isNull(groups.deletedAt)
        )
      );

    const groupBalanceItems: GroupBalanceCheckItem[] = [];
    for (const membership of activeMemberships) {
      const debts = await getSimplifiedGroupDebts(membership.groupId, tx);
      const netBalanceIdr =
        debts.memberBalances.find((m) => m.memberId === membership.memberId)?.netBalanceIdr ?? 0;
      groupBalanceItems.push({
        groupId: membership.groupId,
        groupName: membership.groupName,
        netBalanceIdr,
      });
    }

    assertAccountDeletable(groupBalanceItems);

    const now = new Date();

    // 1. Anonymize all group memberships (respecting is_guest / user_id check constraint)
    await tx
      .update(groupMembers)
      .set({
        userId: null,
        isGuest: true,
        isActive: false,
        displayName: 'Mantan Anggota',
        leftAt: now,
      })
      .where(eq(groupMembers.userId, userId));

    // 2. Clear nullable confirmedByUserId references
    await tx
      .update(settlements)
      .set({ confirmedByUserId: null })
      .where(eq(settlements.confirmedByUserId, userId));

    // 3. Transfer or delete groups where this user is createdByUserId (onDelete: 'restrict')
    const ownedGroups = await tx
      .select({ id: groups.id })
      .from(groups)
      .where(eq(groups.createdByUserId, userId));

    for (const ownedGroup of ownedGroups) {
      const [replacementOwner] = await tx
        .select({ userId: groupMembers.userId })
        .from(groupMembers)
        .where(
          and(
            eq(groupMembers.groupId, ownedGroup.id),
            isNotNull(groupMembers.userId),
            ne(groupMembers.userId, userId)
          )
        )
        .limit(1);

      if (replacementOwner?.userId) {
        await tx
          .update(groups)
          .set({ createdByUserId: replacementOwner.userId })
          .where(eq(groups.id, ownedGroup.id));

        await tx
          .update(settlements)
          .set({ createdByUserId: replacementOwner.userId })
          .where(
            and(
              eq(settlements.groupId, ownedGroup.id),
              eq(settlements.createdByUserId, userId)
            )
          );
      } else {
        // No other registered user remains in this group: remove splits/settlements/members cleanly before deleting group
        await tx.delete(expenseSplits).where(eq(expenseSplits.groupId, ownedGroup.id));
        await tx.delete(settlements).where(eq(settlements.groupId, ownedGroup.id));
        await tx.delete(groupMembers).where(eq(groupMembers.groupId, ownedGroup.id));
        await tx.delete(groups).where(eq(groups.id, ownedGroup.id));
      }
    }

    // 4. Reassign any settlements in external groups still pointing to this deleted user
    const remainingUserSettlements = await tx
      .select({ id: settlements.id, groupId: settlements.groupId })
      .from(settlements)
      .where(eq(settlements.createdByUserId, userId));

    for (const st of remainingUserSettlements) {
      const [groupOwner] = await tx
        .select({ createdByUserId: groups.createdByUserId })
        .from(groups)
        .where(eq(groups.id, st.groupId))
        .limit(1);

      if (groupOwner) {
        await tx
          .update(settlements)
          .set({ createdByUserId: groupOwner.createdByUserId })
          .where(eq(settlements.id, st.id));
      }
    }

    // 5. Delete all user-owned private records & user
    await tx.delete(goalContributions).where(eq(goalContributions.userId, userId));
    await tx.delete(financialGoals).where(eq(financialGoals.userId, userId));
    await tx.delete(billPayments).where(eq(billPayments.userId, userId));
    await tx.delete(recurringBills).where(eq(recurringBills.userId, userId));
    await tx.delete(categoryBudgets).where(eq(categoryBudgets.userId, userId));
    await tx.delete(transactions).where(eq(transactions.userId, userId));
    await tx.delete(wallets).where(eq(wallets.userId, userId));
    await tx.delete(categories).where(eq(categories.userId, userId));

    await tx.delete(users).where(eq(users.id, userId));

    return { deletedUserId: userId };
  });
}
