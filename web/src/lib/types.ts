export interface UserPublic {
  id: string;
  name: string;
  email: string | null;
  avatarUrl: string | null;
  phoneNumber: string | null;
  hasPassword: boolean;
  paymentAccountInfo: string | null;
  paydayDay: number;
  createdAt: string;
}

export interface AuthResponse {
  accessToken: string;
  refreshToken?: string | null;
  tokenType: 'Bearer';
  user: UserPublic;
}

export interface ApiErrorPayload {
  error: string;
  message: string;
  details?: unknown;
}

export interface HealthResponse {
  status: 'ok';
  service: string;
  timestamp: string;
}

export type WalletType = 'cash' | 'bank' | 'ewallet';

export interface WalletDTO {
  id: string;
  userId: string;
  name: string;
  type: WalletType;
  institutionCode: string | null;
  cardNumber: string | null;
  balanceIdr: number;
  isDefault: boolean;
  isArchived: boolean;
  createdAt: string;
  updatedAt: string;
}

export interface CreateWalletRequest {
  name: string;
  type: WalletType;
  institutionCode?: string | null;
  cardNumber?: string | null;
  initialBalanceIdr: number;
  isDefault?: boolean;
}

export interface UpdateWalletRequest {
  name?: string;
  type?: WalletType;
  institutionCode?: string | null;
  cardNumber?: string | null;
  isDefault?: boolean;
  isArchived?: boolean;
}

export type TransactionType = 'income' | 'expense' | 'transfer' | 'group_split';
export type TransactionSource = 'app' | 'shortcut';

export interface TransactionDTO {
  id: string;
  userId: string;
  walletId: string;
  toWalletId: string | null;
  categoryId: string | null;
  groupId: string | null;
  type: TransactionType;
  totalAmountIdr: number;
  personalShareIdr: number;
  note: string | null;
  receiptUrl?: string | null;
  source: TransactionSource;
  idempotencyKey: string | null;
  occurredAt: string;
  createdAt: string;
}

export interface TransactionItemInput {
  name: string;
  quantity: number;
  unitPriceIdr: number;
  subtotalIdr: number;
  assignedMemberId?: string | null;
}

export type SplitMethod = 'equal' | 'exact';

export interface ExactAllocationInput {
  memberId: string;
  amountIdr: number;
}

export interface CreateTransactionRequest {
  type: TransactionType;
  walletId?: string;
  useDefaultWallet?: boolean;
  toWalletId?: string;
  categoryId?: string;
  groupId?: string;
  totalAmountIdr: number;
  note?: string;
  receiptUrl?: string | null;
  source?: TransactionSource;
  idempotencyKey?: string;
  occurredAt?: string;
  splitMethod?: SplitMethod;
  participantMemberIds?: string[];
  exactAllocations?: ExactAllocationInput[];
  items?: TransactionItemInput[];
}

export interface UpdateTransactionRequest {
  walletId?: string;
  toWalletId?: string | null;
  categoryId?: string | null;
  totalAmountIdr?: number;
  note?: string | null;
  receiptUrl?: string | null;
  occurredAt?: string;
  splitMethod?: SplitMethod;
  participantMemberIds?: string[];
  exactAllocations?: ExactAllocationInput[];
  items?: TransactionItemInput[] | null;
}

export interface UpdateTransactionResponse {
  transaction: TransactionDTO;
  splits: ExpenseSplitDTO[];
  walletBalanceIdr: number;
}

export interface ExpenseSplitDTO {
  id: string;
  transactionId: string;
  groupId: string;
  creditorMemberId: string;
  debtorMemberId: string;
  owedAmountIdr: number;
  paidAmountIdr: number;
  status: 'unpaid' | 'partial' | 'settled';
}

export interface CreateTransactionResponse {
  transaction: TransactionDTO;
  splits: ExpenseSplitDTO[];
  walletBalanceIdr: number;
  idempotentReplay: boolean;
}

export interface TransactionItemDTO {
  id: string;
  name: string;
  quantity: number;
  unitPriceIdr: number;
  subtotalIdr: number;
  assignedMemberId: string | null;
  assignedMemberName: string | null;
  sortOrder: number;
}

export interface TransactionSplitDetailDTO {
  id: string;
  creditorMemberId: string;
  creditorName: string;
  debtorMemberId: string;
  debtorName: string;
  owedAmountIdr: number;
  paidAmountIdr: number;
  status: 'unpaid' | 'partial' | 'settled';
}

export interface PaymentAccountDetailsDTO {
  rawText: string | null;
  bankName: string | null;
  accountNumber: string | null;
  accountHolder: string | null;
}

export interface TransactionDetailResponse {
  transaction: TransactionDTO;
  group: { id: string; name: string } | null;
  wallet: { id: string; name: string } | null;
  category: { id: string; name: string } | null;
  payer: {
    memberId: string | null;
    displayName: string;
  };
  payerPaymentAccount: PaymentAccountDetailsDTO;
  items: TransactionItemDTO[];
  splits: TransactionSplitDetailDTO[];
  viewerMemberId: string | null;
  canDelete?: boolean;
  canEdit?: boolean;
}

export interface DeleteTransactionResponse {
  deletedTransactionId: string;
  reversedWalletId: string;
  walletBalanceIdr: number;
  reversedToWalletId: string | null;
  toWalletBalanceIdr: number | null;
  reopenedBillMonthKey: string | null;
  adjustedGoalId: string | null;
  message: string;
}

export interface DashboardSummaryResponse {
  periodMonth: string;
  totalWalletBalanceIdr: number;
  monthlyIncomeIdr: number;
  monthlyExpenseIdr: number;
  monthlyBudgetLimitIdr: number;
  monthlyPersonalBurdenActualIdr: number;
  netCashflowIdr: number;
  totalReceivableIdr: number;
  totalPayableIdr: number;
}

export type CategoryBucket = 'income' | 'expense' | 'bill' | 'debt' | 'savings';
export type BudgetStatus = 'on_track' | 'over_budget';

export interface CategoryBudgetItem {
  categoryId: string;
  categoryName: string;
  bucket: CategoryBucket;
  type: 'income' | 'expense';
  icon: string;
  colorHex: string;
  expectedIdr: number;
  actualIdr: number;
  remainingIdr: number;
  status: BudgetStatus;
}

export interface BucketSummaryItem {
  bucket: CategoryBucket;
  expectedIdr: number;
  actualIdr: number;
  remainingIdr: number;
  status: BudgetStatus;
}

export interface BudgetsSummaryResponse {
  month: string;
  rolloverBalanceIdr: number;
  totalExpectedExpenseIdr: number;
  totalActualExpenseIdr: number;
  totalRemainingExpenseIdr: number;
  personalBurdenLimitIdr: number;
  personalBurdenActualIdr: number;
  status: BudgetStatus;
  buckets: BucketSummaryItem[];
  categories: CategoryBudgetItem[];
}

export type AllowedOcrMimeType = 'image/jpeg' | 'image/png' | 'image/webp';

export interface ParseReceiptRequest {
  imageBase64: string;
  mimeType: AllowedOcrMimeType;
  categories?: string[];
}

export interface ParsedReceiptItem {
  name: string;
  quantity: number;
  unitPriceIdr: number;
  subtotalIdr: number;
}

export interface ParseReceiptResponse {
  totalAmountIdr: number;
  itemsSubtotalIdr: number;
  adjustmentIdr: number;
  transactionDate: string | null;
  suggestedCategoryName: string | null;
  items: ParsedReceiptItem[];
  parserSource: 'ai';
}

export interface GroupDTO {
  id: string;
  name: string;
  description: string | null;
  inviteCode: string;
  createdByUserId: string;
  isArchived: boolean;
  createdAt: string;
}

export interface GroupMemberDTO {
  id: string;
  groupId: string;
  userId: string | null;
  displayName: string;
  role: 'admin' | 'member';
  isGuest: boolean;
  isActive: boolean;
  joinedAt: string;
  leftAt: string | null;
}

export interface GroupMembershipResponse {
  group: GroupDTO;
  membership: GroupMemberDTO;
}

export interface MemberBalanceDTO {
  memberId: string;
  userId: string | null;
  displayName: string;
  isGuest: boolean;
  isActive: boolean;
  avatarUrl?: string | null;
  paymentAccountInfo?: string | null;
  netBalanceIdr: number;
}

export interface SimplifiedDebtDTO {
  fromMemberId: string;
  fromDisplayName: string;
  toMemberId: string;
  toDisplayName: string;
  amountIdr: number;
}

export interface GroupBalancesResponse {
  groupId: string;
  memberBalances: MemberBalanceDTO[];
  simplifiedDebts: SimplifiedDebtDTO[];
}

export type GroupMemberStatus = 'active' | 'pending' | 'inactive';

export interface GroupMemberManagementItemDTO {
  memberId: string;
  groupId: string;
  userId: string | null;
  displayName: string;
  role: 'admin' | 'member';
  isGuest: boolean;
  isActive: boolean;
  status: GroupMemberStatus;
  avatarUrl: string | null;
  netBalanceIdr: number;
  joinedAt: string;
  leftAt: string | null;
}

export interface GroupMembersManagementResponse {
  groupId: string;
  members: GroupMemberManagementItemDTO[];
}

export interface RemoveGroupMemberResponse {
  memberId: string;
  action: 'deleted' | 'deactivated';
}

export interface DeleteGroupResponse {
  deleted: true;
  groupId: string;
  deletedAt: string;
}

export type SettlementStatus = 'pending' | 'confirmed' | 'rejected';

export interface SettlementDTO {
  id: string;
  groupId: string;
  fromMemberId: string;
  toMemberId: string;
  amountIdr: number;
  fromWalletId: string | null;
  toWalletId: string | null;
  status: SettlementStatus;
  note: string | null;
  rejectionReason: string | null;
  ocrExtractedAmountIdr: number | null;
  ocrRawSnippet: string | null;
  createdByUserId: string;
  confirmedByUserId: string | null;
  confirmedAt: string | null;
  createdAt: string;
}

export interface GroupSettlementItemDTO {
  settlement: SettlementDTO;
  fromDisplayName: string;
  toDisplayName: string;
  viewerRole: 'creditor' | 'debtor' | 'observer';
}

export interface CreateSettlementRequest {
  fromMemberId?: string;
  toMemberId: string;
  amountIdr: number;
  fromWalletId?: string;
  toWalletId?: string;
  note?: string;
  ocrExtractedAmountIdr?: number;
  ocrRawSnippet?: string;
}

export interface ConfirmSettlementResponse {
  settlement: SettlementDTO;
  allocatedSplits: Array<{
    splitId: string;
    allocatedAmountIdr: number;
    newStatus: 'partial' | 'settled';
  }>;
  unallocatedAmountIdr: number;
}

export interface TopSpendingCategoryItem {
  categoryId: string | null;
  categoryName: string;
  bucket: CategoryBucket;
  icon: string;
  colorHex: string;
  totalIdr: number;
  percentageBps: number;
}

export interface MonthlyAnalyticsResponse {
  month: string;
  totalSpendingIdr: number;
  categories: TopSpendingCategoryItem[];
}

export interface UpsertBudgetItem {
  categoryId: string;
  expectedAmountIdr: number;
}

export type RecurringBillType = 'bill' | 'debt';
export type RecurringBillMonthStatus = 'paid' | 'unpaid' | 'overdue';

export interface BillPaymentSummaryDTO {
  id: string;
  monthKey: string;
  transactionId: string;
  paidAmountIdr: number;
  paidAt: string;
}

export interface RecurringBillDTO {
  id: string;
  userId: string;
  categoryId: string;
  categoryName: string;
  walletId: string | null;
  walletName: string | null;
  title: string;
  billType: RecurringBillType;
  amountIdr: number;
  dueDay: number;
  isActive: boolean;
  monthStatus: RecurringBillMonthStatus;
  payment: BillPaymentSummaryDTO | null;
  createdAt: string;
  updatedAt: string;
}

export interface BillsListResponse {
  month: string;
  bills: RecurringBillDTO[];
}

export interface CreateBillRequest {
  title: string;
  categoryId: string;
  walletId?: string | null;
  billType: RecurringBillType;
  amountIdr: number;
  dueDay: number;
}

export interface UpdateBillRequest {
  title?: string;
  categoryId?: string;
  walletId?: string | null;
  billType?: RecurringBillType;
  amountIdr?: number;
  dueDay?: number;
  isActive?: boolean;
}

export interface PayBillRequest {
  monthKey?: string;
  walletId?: string;
  amountIdr?: number;
  note?: string;
}

export interface PayBillResponse {
  payment: BillPaymentSummaryDTO;
  transaction: TransactionDTO;
  walletBalanceIdr: number;
}

export type GoalStatus = 'not_started' | 'in_progress' | 'completed' | 'paused';

export interface GoalStepDTO {
  id: string;
  goalId: string;
  title: string;
  isCompleted: boolean;
  sortOrder: number;
  createdAt: string;
}

export interface GoalContributionDTO {
  id: string;
  goalId: string;
  userId: string;
  transactionId: string | null;
  walletId: string | null;
  walletName: string | null;
  amountIdr: number;
  note: string | null;
  contributedAt: string;
}

export interface FinancialGoalDTO {
  id: string;
  userId: string;
  areaOfLife: string;
  title: string;
  targetAmountIdr: number;
  currentAmountIdr: number;
  reward: string | null;
  status: GoalStatus;
  deadlineDate: string | null;
  walletId: string | null;
  walletName: string | null;
  progressBps: number;
  steps: GoalStepDTO[];
  contributions: GoalContributionDTO[];
  createdAt: string;
  updatedAt: string;
}

export interface GoalsTrackerSummaryDTO {
  monthlySavingTargetIdr: number;
  monthlySavingActualIdr: number;
  totalAccumulatedIdr: number;
  activeGoalsCount: number;
  completedGoalsCount: number;
}

export interface GoalsListResponse {
  month: string;
  summary: GoalsTrackerSummaryDTO;
  goals: FinancialGoalDTO[];
}

export interface CreateGoalRequest {
  areaOfLife: string;
  title: string;
  targetAmountIdr: number;
  reward?: string | null;
  status?: GoalStatus;
  deadlineDate?: string | null;
  walletId?: string | null;
  steps?: Array<{ title: string; sortOrder?: number }>;
}

export interface UpdateGoalRequest {
  areaOfLife?: string;
  title?: string;
  targetAmountIdr?: number;
  reward?: string | null;
  status?: GoalStatus;
  deadlineDate?: string | null;
  walletId?: string | null;
}

export interface ContributeGoalRequest {
  amountIdr: number;
  walletId?: string | null;
  note?: string | null;
  idempotencyKey?: string;
}

export interface ContributeGoalResponse {
  goal: FinancialGoalDTO;
  contribution: GoalContributionDTO;
  transaction: TransactionDTO | null;
  walletBalanceIdr: number | null;
  idempotentReplay: boolean;
}

export interface UpdateMeRequest {
  displayName?: string;
  phoneNumber?: string | null;
  avatarUrl?: string | null;
  paymentAccountInfo?: string | null;
  paydayDay?: number;
}

export interface ChangePasswordRequest {
  currentPassword: string;
  newPassword: string;
}

export interface ChangePasswordResponse {
  changed: true;
  message: string;
}

export interface DeleteAccountResponse {
  deletedUserId: string;
  message: string;
}
