import { relations, sql } from 'drizzle-orm';
import {
  bigint,
  boolean,
  check,
  index,
  integer,
  pgEnum,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  uuid,
  varchar,
} from 'drizzle-orm/pg-core';

// ============================================================================
// Enums
// ============================================================================

export const walletTypeEnum = pgEnum('wallet_type', ['cash', 'bank', 'ewallet']);

export const categoryTypeEnum = pgEnum('category_type', ['income', 'expense']);

export const categoryBucketEnum = pgEnum('category_bucket', [
  'income',
  'expense',
  'bill',
  'debt',
  'savings',
]);

export const recurringBillTypeEnum = pgEnum('recurring_bill_type', ['bill', 'debt']);

export const goalStatusEnum = pgEnum('goal_status', [
  'not_started',
  'in_progress',
  'completed',
  'paused',
]);

export const groupMemberRoleEnum = pgEnum('group_member_role', ['admin', 'member']);

export const transactionTypeEnum = pgEnum('transaction_type', [
  'income',
  'expense',
  'transfer',
  'group_split',
]);

export const transactionSourceEnum = pgEnum('transaction_source', ['app', 'shortcut']);

export const splitStatusEnum = pgEnum('split_status', ['unpaid', 'partial', 'settled']);

export const settlementStatusEnum = pgEnum('settlement_status', [
  'pending',
  'confirmed',
  'rejected',
]);

// ============================================================================
// 1. users
// ============================================================================

export const users = pgTable(
  'users',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    name: text('name').notNull(),
    email: text('email').unique(),
    passwordHash: text('password_hash'),
    appleSub: text('apple_sub').unique(),
    avatarUrl: text('avatar_url'),
    phoneNumber: text('phone_number'),
    paydayDay: integer('payday_day').notNull().default(1),
    paymentAccountInfo: text('payment_account_info'),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [check('users_payday_day_bounds_chk', sql`${t.paydayDay} >= 1 AND ${t.paydayDay} <= 28`)]
);

// ============================================================================
// 2. wallets
// ============================================================================

export const wallets = pgTable(
  'wallets',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    type: walletTypeEnum('type').notNull().default('bank'),
    institutionCode: text('institution_code'),
    cardNumber: text('card_number'),
    balanceIdr: bigint('balance_idr', { mode: 'number' }).notNull().default(0),
    isDefault: boolean('is_default').notNull().default(false),
    isArchived: boolean('is_archived').notNull().default(false),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('wallets_user_id_idx').on(t.userId),
    uniqueIndex('wallets_user_default_uidx')
      .on(t.userId)
      .where(sql`${t.isDefault} = true AND ${t.isArchived} = false`),
  ]
);

// ============================================================================
// 3. categories
// ============================================================================

export const categories = pgTable(
  'categories',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id').references(() => users.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    type: categoryTypeEnum('type').notNull(),
    bucket: categoryBucketEnum('bucket').notNull().default('expense'),
    icon: text('icon').notNull().default('tag'),
    colorHex: varchar('color_hex', { length: 7 }).notNull().default('#6366F1'),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [index('categories_user_id_idx').on(t.userId)]
);

// ============================================================================
// 4. groups
// ============================================================================

export const groups = pgTable('groups', {
  id: uuid('id').defaultRandom().primaryKey(),
  name: text('name').notNull(),
  description: text('description'),
  inviteCode: varchar('invite_code', { length: 6 }).notNull().unique(),
  createdByUserId: uuid('created_by_user_id')
    .notNull()
    .references(() => users.id, { onDelete: 'restrict' }),
  isArchived: boolean('is_archived').notNull().default(false),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
});

// ============================================================================
// 5. group_members (supports Guest Member with nullable userId)
// ============================================================================

export const groupMembers = pgTable(
  'group_members',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    groupId: uuid('group_id')
      .notNull()
      .references(() => groups.id, { onDelete: 'cascade' }),
    userId: uuid('user_id').references(() => users.id, { onDelete: 'set null' }),
    displayName: text('display_name').notNull(),
    role: groupMemberRoleEnum('role').notNull().default('member'),
    isGuest: boolean('is_guest').notNull().default(false),
    isActive: boolean('is_active').notNull().default(true),
    isRemovedByAdmin: boolean('is_removed_by_admin').notNull().default(false),
    joinedAt: timestamp('joined_at', { withTimezone: true }).defaultNow().notNull(),
    leftAt: timestamp('left_at', { withTimezone: true }),
  },
  (t) => [
    index('group_members_group_active_idx').on(t.groupId, t.isActive),
    index('group_members_user_id_idx').on(t.userId),
    uniqueIndex('group_members_group_user_active_uidx')
      .on(t.groupId, t.userId)
      .where(sql`${t.userId} IS NOT NULL AND ${t.isActive} = true`),
    check(
      'group_members_guest_consistency_chk',
      sql`(${t.isGuest} = true AND ${t.userId} IS NULL) OR (${t.isGuest} = false AND ${t.userId} IS NOT NULL)`
    ),
  ]
);

// ============================================================================
// 6. transactions
// ============================================================================

export const transactions = pgTable(
  'transactions',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    walletId: uuid('wallet_id')
      .notNull()
      .references(() => wallets.id, { onDelete: 'restrict' }),
    toWalletId: uuid('to_wallet_id').references(() => wallets.id, { onDelete: 'restrict' }),
    categoryId: uuid('category_id').references(() => categories.id, { onDelete: 'set null' }),
    groupId: uuid('group_id').references(() => groups.id, { onDelete: 'set null' }),
    type: transactionTypeEnum('type').notNull(),
    totalAmountIdr: bigint('total_amount_idr', { mode: 'number' }).notNull(),
    personalShareIdr: bigint('personal_share_idr', { mode: 'number' }).notNull().default(0),
    note: text('note'),
    receiptUrl: text('receipt_url'),
    source: transactionSourceEnum('source').notNull().default('app'),
    idempotencyKey: text('idempotency_key'),
    occurredAt: timestamp('occurred_at', { withTimezone: true }).defaultNow().notNull(),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    deletedAt: timestamp('deleted_at', { withTimezone: true }),
  },
  (t) => [
    index('transactions_user_occurred_idx').on(t.userId, t.occurredAt),
    index('transactions_wallet_id_idx').on(t.walletId),
    index('transactions_group_id_idx').on(t.groupId),
    uniqueIndex('transactions_user_idempotency_uidx')
      .on(t.userId, t.idempotencyKey)
      .where(sql`${t.idempotencyKey} IS NOT NULL AND ${t.deletedAt} IS NULL`),
    check('transactions_total_amount_positive_chk', sql`${t.totalAmountIdr} > 0`),
    check(
      'transactions_personal_share_bounds_chk',
      sql`${t.personalShareIdr} >= 0 AND ${t.personalShareIdr} <= ${t.totalAmountIdr}`
    ),
    check(
      'transactions_transfer_target_chk',
      sql`${t.type} <> 'transfer' OR (${t.toWalletId} IS NOT NULL AND ${t.toWalletId} <> ${t.walletId})`
    ),
  ]
);

// ============================================================================
// 6b. transaction_items (v2.1 Itemized Receipt Breakdown & Assigned Member)
// ============================================================================

export const transactionItems = pgTable(
  'transaction_items',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    transactionId: uuid('transaction_id')
      .notNull()
      .references(() => transactions.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    quantity: integer('quantity').notNull().default(1),
    unitPriceIdr: bigint('unit_price_idr', { mode: 'number' }).notNull(),
    subtotalIdr: bigint('subtotal_idr', { mode: 'number' }).notNull(),
    assignedMemberId: uuid('assigned_member_id').references(() => groupMembers.id, {
      onDelete: 'set null',
    }),
    sortOrder: integer('sort_order').notNull().default(0),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('transaction_items_tx_idx').on(t.transactionId, t.sortOrder),
    check('transaction_items_qty_positive_chk', sql`${t.quantity} > 0`),
    check('transaction_items_unit_non_neg_chk', sql`${t.unitPriceIdr} >= 0`),
    check('transaction_items_subtotal_positive_chk', sql`${t.subtotalIdr} > 0`),
  ]
);

// ============================================================================
// 7. expense_splits
// ============================================================================

export const expenseSplits = pgTable(
  'expense_splits',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    transactionId: uuid('transaction_id')
      .notNull()
      .references(() => transactions.id, { onDelete: 'cascade' }),
    groupId: uuid('group_id')
      .notNull()
      .references(() => groups.id, { onDelete: 'cascade' }),
    creditorMemberId: uuid('creditor_member_id')
      .notNull()
      .references(() => groupMembers.id, { onDelete: 'restrict' }),
    debtorMemberId: uuid('debtor_member_id')
      .notNull()
      .references(() => groupMembers.id, { onDelete: 'restrict' }),
    owedAmountIdr: bigint('owed_amount_idr', { mode: 'number' }).notNull(),
    paidAmountIdr: bigint('paid_amount_idr', { mode: 'number' }).notNull().default(0),
    status: splitStatusEnum('status').notNull().default('unpaid'),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('expense_splits_transaction_id_idx').on(t.transactionId),
    index('expense_splits_fifo_idx').on(
      t.groupId,
      t.creditorMemberId,
      t.debtorMemberId,
      t.status,
      t.createdAt
    ),
    check('expense_splits_owed_positive_chk', sql`${t.owedAmountIdr} > 0`),
    check(
      'expense_splits_paid_bounds_chk',
      sql`${t.paidAmountIdr} >= 0 AND ${t.paidAmountIdr} <= ${t.owedAmountIdr}`
    ),
  ]
);

// ============================================================================
// 8. settlements
// ============================================================================

export const settlements = pgTable(
  'settlements',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    groupId: uuid('group_id')
      .notNull()
      .references(() => groups.id, { onDelete: 'cascade' }),
    fromMemberId: uuid('from_member_id')
      .notNull()
      .references(() => groupMembers.id, { onDelete: 'restrict' }),
    toMemberId: uuid('to_member_id')
      .notNull()
      .references(() => groupMembers.id, { onDelete: 'restrict' }),
    amountIdr: bigint('amount_idr', { mode: 'number' }).notNull(),
    fromWalletId: uuid('from_wallet_id').references(() => wallets.id, { onDelete: 'set null' }),
    toWalletId: uuid('to_wallet_id').references(() => wallets.id, { onDelete: 'set null' }),
    status: settlementStatusEnum('status').notNull().default('pending'),
    note: text('note'),
    rejectionReason: text('rejection_reason'),
    ocrExtractedAmountIdr: bigint('ocr_extracted_amount_idr', { mode: 'number' }),
    ocrRawSnippet: text('ocr_raw_snippet'),
    createdByUserId: uuid('created_by_user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'restrict' }),
    confirmedByUserId: uuid('confirmed_by_user_id').references(() => users.id, {
      onDelete: 'set null',
    }),
    confirmedAt: timestamp('confirmed_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('settlements_group_status_idx').on(t.groupId, t.status),
    index('settlements_to_member_status_idx').on(t.toMemberId, t.status),
    index('settlements_from_member_status_idx').on(t.fromMemberId, t.status),
    check('settlements_amount_positive_chk', sql`${t.amountIdr} > 0`),
    check('settlements_distinct_members_chk', sql`${t.fromMemberId} <> ${t.toMemberId}`),
    check(
      'settlements_ocr_amount_positive_chk',
      sql`${t.ocrExtractedAmountIdr} IS NULL OR ${t.ocrExtractedAmountIdr} > 0`
    ),
  ]
);

// ============================================================================
// 9. category_budgets (5-Bucket Monthly Budget Targets)
// ============================================================================

export const categoryBudgets = pgTable(
  'category_budgets',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    categoryId: uuid('category_id')
      .notNull()
      .references(() => categories.id, { onDelete: 'cascade' }),
    monthKey: varchar('month_key', { length: 7 }).notNull(),
    expectedAmountIdr: bigint('expected_amount_idr', { mode: 'number' }).notNull().default(0),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    uniqueIndex('category_budgets_user_cat_month_uidx').on(t.userId, t.categoryId, t.monthKey),
    index('category_budgets_user_month_idx').on(t.userId, t.monthKey),
    check('category_budgets_expected_non_negative_chk', sql`${t.expectedAmountIdr} >= 0`),
  ]
);

// ============================================================================
// 10. recurring_bills (Bill & Debt Tracker)
// ============================================================================

export const recurringBills = pgTable(
  'recurring_bills',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    categoryId: uuid('category_id')
      .notNull()
      .references(() => categories.id, { onDelete: 'restrict' }),
    walletId: uuid('wallet_id').references(() => wallets.id, { onDelete: 'set null' }),
    title: text('title').notNull(),
    billType: recurringBillTypeEnum('bill_type').notNull().default('bill'),
    amountIdr: bigint('amount_idr', { mode: 'number' }).notNull(),
    dueDay: integer('due_day').notNull(),
    isActive: boolean('is_active').notNull().default(true),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('recurring_bills_user_active_idx').on(t.userId, t.isActive),
    check('recurring_bills_amount_positive_chk', sql`${t.amountIdr} > 0`),
    check('recurring_bills_due_day_bounds_chk', sql`${t.dueDay} >= 1 AND ${t.dueDay} <= 31`),
  ]
);

// ============================================================================
// 11. bill_payments (Monthly Recurring Bill Settlement Lock)
// ============================================================================

export const billPayments = pgTable(
  'bill_payments',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    recurringBillId: uuid('recurring_bill_id')
      .notNull()
      .references(() => recurringBills.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    monthKey: varchar('month_key', { length: 7 }).notNull(),
    transactionId: uuid('transaction_id')
      .notNull()
      .references(() => transactions.id, { onDelete: 'restrict' }),
    paidAmountIdr: bigint('paid_amount_idr', { mode: 'number' }).notNull(),
    paidAt: timestamp('paid_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    uniqueIndex('bill_payments_bill_month_uidx').on(t.recurringBillId, t.monthKey),
    index('bill_payments_user_month_idx').on(t.userId, t.monthKey),
    check('bill_payments_paid_positive_chk', sql`${t.paidAmountIdr} > 0`),
  ]
);

// ============================================================================
// 12. financial_goals (Savings & Financial Goal Tracker v1.3)
// ============================================================================

export const financialGoals = pgTable(
  'financial_goals',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    areaOfLife: text('area_of_life').notNull().default('Keuangan'),
    title: text('title').notNull(),
    targetAmountIdr: bigint('target_amount_idr', { mode: 'number' }).notNull().default(0),
    currentAmountIdr: bigint('current_amount_idr', { mode: 'number' }).notNull().default(0),
    reward: text('reward'),
    status: goalStatusEnum('status').notNull().default('not_started'),
    deadlineDate: timestamp('deadline_date', { withTimezone: true }),
    walletId: uuid('wallet_id').references(() => wallets.id, { onDelete: 'set null' }),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('financial_goals_user_status_idx').on(t.userId, t.status),
    check('financial_goals_target_non_negative_chk', sql`${t.targetAmountIdr} >= 0`),
    check('financial_goals_current_non_negative_chk', sql`${t.currentAmountIdr} >= 0`),
  ]
);

// ============================================================================
// 13. goal_steps (Checklist Langkah Target)
// ============================================================================

export const goalSteps = pgTable(
  'goal_steps',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    goalId: uuid('goal_id')
      .notNull()
      .references(() => financialGoals.id, { onDelete: 'cascade' }),
    title: text('title').notNull(),
    isCompleted: boolean('is_completed').notNull().default(false),
    sortOrder: integer('sort_order').notNull().default(0),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [index('goal_steps_goal_sort_idx').on(t.goalId, t.sortOrder, t.createdAt)]
);

// ============================================================================
// 14. goal_contributions (Riwayat Setoran Target Tabungan & Investasi)
// ============================================================================

export const goalContributions = pgTable(
  'goal_contributions',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    goalId: uuid('goal_id')
      .notNull()
      .references(() => financialGoals.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    transactionId: uuid('transaction_id').references(() => transactions.id, { onDelete: 'set null' }),
    walletId: uuid('wallet_id').references(() => wallets.id, { onDelete: 'set null' }),
    amountIdr: bigint('amount_idr', { mode: 'number' }).notNull(),
    note: text('note'),
    idempotencyKey: text('idempotency_key'),
    contributedAt: timestamp('contributed_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [
    index('goal_contributions_goal_date_idx').on(t.goalId, t.contributedAt),
    index('goal_contributions_user_date_idx').on(t.userId, t.contributedAt),
    uniqueIndex('goal_contributions_user_idempotency_uidx')
      .on(t.userId, t.idempotencyKey)
      .where(sql`${t.idempotencyKey} IS NOT NULL`),
    check('goal_contributions_amount_positive_chk', sql`${t.amountIdr} > 0`),
  ]
);

// ============================================================================
// Relations
// ============================================================================

export const usersRelations = relations(users, ({ many }) => ({
  wallets: many(wallets),
  categories: many(categories),
  createdGroups: many(groups),
  groupMemberships: many(groupMembers),
  transactions: many(transactions),
  categoryBudgets: many(categoryBudgets),
  recurringBills: many(recurringBills),
  billPayments: many(billPayments),
  financialGoals: many(financialGoals),
  goalContributions: many(goalContributions),
}));

export const walletsRelations = relations(wallets, ({ one, many }) => ({
  user: one(users, {
    fields: [wallets.userId],
    references: [users.id],
  }),
  transactions: many(transactions, { relationName: 'sourceWallet' }),
  incomingTransfers: many(transactions, { relationName: 'destinationWallet' }),
}));

export const categoriesRelations = relations(categories, ({ one, many }) => ({
  user: one(users, {
    fields: [categories.userId],
    references: [users.id],
  }),
  transactions: many(transactions),
  categoryBudgets: many(categoryBudgets),
  recurringBills: many(recurringBills),
}));

export const groupsRelations = relations(groups, ({ one, many }) => ({
  createdBy: one(users, {
    fields: [groups.createdByUserId],
    references: [users.id],
  }),
  members: many(groupMembers),
  transactions: many(transactions),
  expenseSplits: many(expenseSplits),
  settlements: many(settlements),
}));

export const groupMembersRelations = relations(groupMembers, ({ one, many }) => ({
  group: one(groups, {
    fields: [groupMembers.groupId],
    references: [groups.id],
  }),
  user: one(users, {
    fields: [groupMembers.userId],
    references: [users.id],
  }),
  creditedSplits: many(expenseSplits, { relationName: 'creditorMember' }),
  debitedSplits: many(expenseSplits, { relationName: 'debtorMember' }),
  outgoingSettlements: many(settlements, { relationName: 'settlementPayer' }),
  incomingSettlements: many(settlements, { relationName: 'settlementPayee' }),
}));

export const transactionsRelations = relations(transactions, ({ one, many }) => ({
  user: one(users, {
    fields: [transactions.userId],
    references: [users.id],
  }),
  wallet: one(wallets, {
    fields: [transactions.walletId],
    references: [wallets.id],
    relationName: 'sourceWallet',
  }),
  toWallet: one(wallets, {
    fields: [transactions.toWalletId],
    references: [wallets.id],
    relationName: 'destinationWallet',
  }),
  category: one(categories, {
    fields: [transactions.categoryId],
    references: [categories.id],
  }),
  group: one(groups, {
    fields: [transactions.groupId],
    references: [groups.id],
  }),
  splits: many(expenseSplits),
  items: many(transactionItems),
}));

export const transactionItemsRelations = relations(transactionItems, ({ one }) => ({
  transaction: one(transactions, {
    fields: [transactionItems.transactionId],
    references: [transactions.id],
  }),
  assignedMember: one(groupMembers, {
    fields: [transactionItems.assignedMemberId],
    references: [groupMembers.id],
  }),
}));

export const expenseSplitsRelations = relations(expenseSplits, ({ one }) => ({
  transaction: one(transactions, {
    fields: [expenseSplits.transactionId],
    references: [transactions.id],
  }),
  group: one(groups, {
    fields: [expenseSplits.groupId],
    references: [groups.id],
  }),
  creditorMember: one(groupMembers, {
    fields: [expenseSplits.creditorMemberId],
    references: [groupMembers.id],
    relationName: 'creditorMember',
  }),
  debtorMember: one(groupMembers, {
    fields: [expenseSplits.debtorMemberId],
    references: [groupMembers.id],
    relationName: 'debtorMember',
  }),
}));

export const settlementsRelations = relations(settlements, ({ one }) => ({
  group: one(groups, {
    fields: [settlements.groupId],
    references: [groups.id],
  }),
  fromMember: one(groupMembers, {
    fields: [settlements.fromMemberId],
    references: [groupMembers.id],
    relationName: 'settlementPayer',
  }),
  toMember: one(groupMembers, {
    fields: [settlements.toMemberId],
    references: [groupMembers.id],
    relationName: 'settlementPayee',
  }),
  fromWallet: one(wallets, {
    fields: [settlements.fromWalletId],
    references: [wallets.id],
  }),
  toWallet: one(wallets, {
    fields: [settlements.toWalletId],
    references: [wallets.id],
  }),
  createdBy: one(users, {
    fields: [settlements.createdByUserId],
    references: [users.id],
  }),
  confirmedBy: one(users, {
    fields: [settlements.confirmedByUserId],
    references: [users.id],
  }),
}));

export const categoryBudgetsRelations = relations(categoryBudgets, ({ one }) => ({
  user: one(users, {
    fields: [categoryBudgets.userId],
    references: [users.id],
  }),
  category: one(categories, {
    fields: [categoryBudgets.categoryId],
    references: [categories.id],
  }),
}));

export const recurringBillsRelations = relations(recurringBills, ({ one, many }) => ({
  user: one(users, {
    fields: [recurringBills.userId],
    references: [users.id],
  }),
  category: one(categories, {
    fields: [recurringBills.categoryId],
    references: [categories.id],
  }),
  wallet: one(wallets, {
    fields: [recurringBills.walletId],
    references: [wallets.id],
  }),
  payments: many(billPayments),
}));

export const billPaymentsRelations = relations(billPayments, ({ one }) => ({
  recurringBill: one(recurringBills, {
    fields: [billPayments.recurringBillId],
    references: [recurringBills.id],
  }),
  user: one(users, {
    fields: [billPayments.userId],
    references: [users.id],
  }),
  transaction: one(transactions, {
    fields: [billPayments.transactionId],
    references: [transactions.id],
  }),
}));

export const financialGoalsRelations = relations(financialGoals, ({ one, many }) => ({
  user: one(users, {
    fields: [financialGoals.userId],
    references: [users.id],
  }),
  wallet: one(wallets, {
    fields: [financialGoals.walletId],
    references: [wallets.id],
  }),
  steps: many(goalSteps),
  contributions: many(goalContributions),
}));

export const goalStepsRelations = relations(goalSteps, ({ one }) => ({
  goal: one(financialGoals, {
    fields: [goalSteps.goalId],
    references: [financialGoals.id],
  }),
}));

export const goalContributionsRelations = relations(goalContributions, ({ one }) => ({
  goal: one(financialGoals, {
    fields: [goalContributions.goalId],
    references: [financialGoals.id],
  }),
  user: one(users, {
    fields: [goalContributions.userId],
    references: [users.id],
  }),
  transaction: one(transactions, {
    fields: [goalContributions.transactionId],
    references: [transactions.id],
  }),
  wallet: one(wallets, {
    fields: [goalContributions.walletId],
    references: [wallets.id],
  }),
}));
