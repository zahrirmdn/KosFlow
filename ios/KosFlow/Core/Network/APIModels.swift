import Foundation

// MARK: - Formatting Helper (Integer IDR)

enum IDRFormatter {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "id_ID")
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        return f
    }()

    static func format(_ amountIdr: Int64) -> String {
        formatter.string(from: NSNumber(value: amountIdr)) ?? "Rp\(amountIdr)"
    }
}

// MARK: - Error Response

struct APIErrorResponse: Codable, Sendable {
    let error: String
    let message: String
}

// MARK: - Auth

struct RegisterRequest: Codable, Sendable {
    let name: String
    let email: String
    let password: String
}

struct LoginRequest: Codable, Sendable {
    let email: String
    let password: String
}

struct AppleAuthRequest: Codable, Sendable {
    let identityToken: String
    let fullName: String?
    let email: String?
}

struct UserDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let email: String?
    let avatarUrl: String?
    let phoneNumber: String?
    let hasPassword: Bool?
    let paymentAccountInfo: String?
    let paydayDay: Int?
    let createdAt: String
}

struct UpdateMeRequest: Codable, Sendable {
    let displayName: String?
    let phoneNumber: String?
    let avatarUrl: String?
    let paymentAccountInfo: String?
    let paydayDay: Int?

    init(
        displayName: String? = nil,
        phoneNumber: String? = nil,
        avatarUrl: String? = nil,
        paymentAccountInfo: String? = nil,
        paydayDay: Int? = nil
    ) {
        self.displayName = displayName
        self.phoneNumber = phoneNumber
        self.avatarUrl = avatarUrl
        self.paymentAccountInfo = paymentAccountInfo
        self.paydayDay = paydayDay
    }
}

struct ChangePasswordRequest: Codable, Sendable {
    let currentPassword: String
    let newPassword: String
}

struct ChangePasswordResponse: Codable, Sendable {
    let changed: Bool
    let message: String
}

struct UnsettledGroupItemDTO: Codable, Sendable, Identifiable {
    let groupId: String
    let groupName: String
    let netBalanceIdr: Int64

    var id: String { groupId }
}

struct DeleteAccountResponse: Codable, Sendable {
    let deletedUserId: String
    let message: String
}

struct AuthResponse: Codable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let tokenType: String
    let user: UserDTO
}

// MARK: - Wallets

enum WalletType: String, Codable, CaseIterable, Sendable, Identifiable {
    case cash
    case bank
    case ewallet

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cash: return "Tunai"
        case .bank: return "Bank"
        case .ewallet: return "E-Wallet"
        }
    }

    var systemImage: String {
        switch self {
        case .cash: return "banknote"
        case .bank: return "building.columns"
        case .ewallet: return "iphone.gen3"
        }
    }
}

struct WalletDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let userId: String
    let name: String
    let type: WalletType
    let institutionCode: String?
    let cardNumber: String?
    let balanceIdr: Int64
    let isDefault: Bool
    let isArchived: Bool
    let createdAt: String
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, userId, name, type, institutionCode, cardNumber, balanceIdr, isDefault, isArchived, createdAt, updatedAt
    }

    init(
        id: String,
        userId: String,
        name: String,
        type: WalletType,
        institutionCode: String? = nil,
        cardNumber: String? = nil,
        balanceIdr: Int64,
        isDefault: Bool,
        isArchived: Bool,
        createdAt: String,
        updatedAt: String
    ) {
        self.id = id
        self.userId = userId
        self.name = name
        self.type = type
        self.institutionCode = institutionCode
        self.cardNumber = cardNumber
        self.balanceIdr = balanceIdr
        self.isDefault = isDefault
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        userId = try c.decode(String.self, forKey: .userId)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decode(WalletType.self, forKey: .type)
        institutionCode = try c.decodeIfPresent(String.self, forKey: .institutionCode)
        cardNumber = try c.decodeIfPresent(String.self, forKey: .cardNumber)
        balanceIdr = try c.decode(Int64.self, forKey: .balanceIdr)
        isDefault = try c.decode(Bool.self, forKey: .isDefault)
        isArchived = try c.decode(Bool.self, forKey: .isArchived)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        updatedAt = try c.decode(String.self, forKey: .updatedAt)
    }
}

struct WalletsResponse: Codable, Sendable {
    let wallets: [WalletDTO]
}

struct WalletResponse: Codable, Sendable {
    let wallet: WalletDTO
}

struct CreateWalletRequest: Codable, Sendable {
    let name: String
    let type: WalletType
    let institutionCode: String?
    let cardNumber: String?
    let initialBalanceIdr: Int64
    let isDefault: Bool
}

struct UpdateWalletRequest: Codable, Sendable {
    let name: String?
    let type: WalletType?
    let institutionCode: String?
    let cardNumber: String?
    let isDefault: Bool?
    let isArchived: Bool?
}

// MARK: - Transactions & Splits

enum TransactionType: String, Codable, CaseIterable, Sendable {
    case income
    case expense
    case transfer
    case groupSplit = "group_split"

    var displayName: String {
        switch self {
        case .income: return "Pemasukan"
        case .expense: return "Pengeluaran"
        case .transfer: return "Transfer"
        case .groupSplit: return "Patungan Grup"
        }
    }
}

enum TransactionSource: String, Codable, Sendable {
    case app
    case shortcut
}

enum SplitMethod: String, Codable, CaseIterable, Sendable, Identifiable {
    case equal
    case exact

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .equal: return "Bagi Rata"
        case .exact: return "Custom"
        }
    }
}

enum SplitStatus: String, Codable, Sendable {
    case unpaid
    case partial
    case settled
}

struct ExactAllocationRequest: Codable, Sendable {
    let memberId: String
    let amountIdr: Int64
}

struct TransactionItemInputRequest: Codable, Sendable, Hashable {
    let name: String
    let quantity: Int
    let unitPriceIdr: Int64
    let subtotalIdr: Int64
    let assignedMemberId: String?
}

struct CreateTransactionRequest: Codable, Sendable {
    let type: TransactionType
    let walletId: String?
    let useDefaultWallet: Bool
    let toWalletId: String?
    let categoryId: String?
    let groupId: String?
    let totalAmountIdr: Int64
    let note: String?
    let receiptUrl: String?
    let source: TransactionSource
    let idempotencyKey: String?
    let occurredAt: String?
    let splitMethod: SplitMethod?
    let participantMemberIds: [String]?
    let exactAllocations: [ExactAllocationRequest]?
    let items: [TransactionItemInputRequest]?

    init(
        type: TransactionType,
        walletId: String?,
        useDefaultWallet: Bool,
        toWalletId: String?,
        categoryId: String?,
        groupId: String?,
        totalAmountIdr: Int64,
        note: String?,
        receiptUrl: String? = nil,
        source: TransactionSource,
        idempotencyKey: String?,
        occurredAt: String?,
        splitMethod: SplitMethod?,
        participantMemberIds: [String]?,
        exactAllocations: [ExactAllocationRequest]?,
        items: [TransactionItemInputRequest]? = nil
    ) {
        self.type = type
        self.walletId = walletId
        self.useDefaultWallet = useDefaultWallet
        self.toWalletId = toWalletId
        self.categoryId = categoryId
        self.groupId = groupId
        self.totalAmountIdr = totalAmountIdr
        self.note = note
        self.receiptUrl = receiptUrl
        self.source = source
        self.idempotencyKey = idempotencyKey
        self.occurredAt = occurredAt
        self.splitMethod = splitMethod
        self.participantMemberIds = participantMemberIds
        self.exactAllocations = exactAllocations
        self.items = items
    }
}

struct TransactionDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let userId: String
    let walletId: String
    let toWalletId: String?
    let categoryId: String?
    let groupId: String?
    let type: TransactionType
    let totalAmountIdr: Int64
    let personalShareIdr: Int64
    let note: String?
    let receiptUrl: String?
    let source: TransactionSource
    let idempotencyKey: String?
    let occurredAt: String
    let createdAt: String
}

struct ExpenseSplitDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let transactionId: String
    let groupId: String
    let creditorMemberId: String
    let debtorMemberId: String
    let owedAmountIdr: Int64
    let paidAmountIdr: Int64
    let status: SplitStatus
}

struct TransactionsResponse: Codable, Sendable {
    let transactions: [TransactionDTO]
}

struct CreateTransactionResponse: Codable, Sendable {
    let transaction: TransactionDTO
    let splits: [ExpenseSplitDTO]
    let walletBalanceIdr: Int64
    let idempotentReplay: Bool
}

// MARK: - Dashboard

struct DashboardSummaryDTO: Codable, Sendable {
    let periodMonth: String
    let totalWalletBalanceIdr: Int64
    let monthlyIncomeIdr: Int64
    let monthlyExpenseIdr: Int64
    let monthlyBudgetLimitIdr: Int64
    let monthlyPersonalBurdenActualIdr: Int64
    let netCashflowIdr: Int64
    let totalReceivableIdr: Int64
    let totalPayableIdr: Int64

    enum CodingKeys: String, CodingKey {
        case periodMonth
        case totalWalletBalanceIdr
        case monthlyIncomeIdr
        case monthlyExpenseIdr
        case monthlyBudgetLimitIdr
        case monthlyPersonalBurdenActualIdr
        case netCashflowIdr
        case totalReceivableIdr
        case totalPayableIdr
    }

    init(
        periodMonth: String,
        totalWalletBalanceIdr: Int64,
        monthlyIncomeIdr: Int64,
        monthlyExpenseIdr: Int64,
        monthlyBudgetLimitIdr: Int64 = 0,
        monthlyPersonalBurdenActualIdr: Int64 = 0,
        netCashflowIdr: Int64,
        totalReceivableIdr: Int64,
        totalPayableIdr: Int64
    ) {
        self.periodMonth = periodMonth
        self.totalWalletBalanceIdr = totalWalletBalanceIdr
        self.monthlyIncomeIdr = monthlyIncomeIdr
        self.monthlyExpenseIdr = monthlyExpenseIdr
        self.monthlyBudgetLimitIdr = monthlyBudgetLimitIdr
        self.monthlyPersonalBurdenActualIdr = monthlyPersonalBurdenActualIdr
        self.netCashflowIdr = netCashflowIdr
        self.totalReceivableIdr = totalReceivableIdr
        self.totalPayableIdr = totalPayableIdr
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        periodMonth = try container.decode(String.self, forKey: .periodMonth)
        totalWalletBalanceIdr = try container.decode(Int64.self, forKey: .totalWalletBalanceIdr)
        monthlyIncomeIdr = try container.decode(Int64.self, forKey: .monthlyIncomeIdr)
        monthlyExpenseIdr = try container.decode(Int64.self, forKey: .monthlyExpenseIdr)
        monthlyBudgetLimitIdr = try container.decodeIfPresent(Int64.self, forKey: .monthlyBudgetLimitIdr) ?? 0
        monthlyPersonalBurdenActualIdr = try container.decodeIfPresent(Int64.self, forKey: .monthlyPersonalBurdenActualIdr) ?? monthlyExpenseIdr
        netCashflowIdr = try container.decode(Int64.self, forKey: .netCashflowIdr)
        totalReceivableIdr = try container.decode(Int64.self, forKey: .totalReceivableIdr)
        totalPayableIdr = try container.decode(Int64.self, forKey: .totalPayableIdr)
    }
}

// MARK: - Groups

enum GroupMemberRole: String, Codable, Sendable {
    case admin
    case member
}

struct GroupDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let description: String?
    let inviteCode: String
    let createdByUserId: String
    let isArchived: Bool
    let createdAt: String
}

struct GroupMemberDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let groupId: String
    let userId: String?
    let displayName: String
    let role: GroupMemberRole
    let isGuest: Bool
    let isActive: Bool
    let joinedAt: String
    let leftAt: String?
}

struct GroupsResponse: Codable, Sendable {
    let groups: [GroupDTO]
}

struct GroupMembershipResponse: Codable, Sendable {
    let group: GroupDTO
    let membership: GroupMemberDTO
}

struct MembershipResponse: Codable, Sendable {
    let membership: GroupMemberDTO
}

struct CreateGroupRequest: Codable, Sendable {
    let name: String
    let description: String?
    let displayName: String?
}

struct JoinGroupRequest: Codable, Sendable {
    let inviteCode: String
    let displayName: String?
}

struct AddGuestMemberRequest: Codable, Sendable {
    let displayName: String
}

struct MemberBalanceDTO: Codable, Sendable, Identifiable, Hashable {
    var id: String { memberId }
    let memberId: String
    let userId: String?
    let displayName: String
    let isGuest: Bool
    let isActive: Bool
    let avatarUrl: String?
    let paymentAccountInfo: String?
    let netBalanceIdr: Int64
}

struct SimplifiedDebtDTO: Codable, Sendable, Identifiable, Hashable {
    var id: String { "\(fromMemberId)->\(toMemberId)" }
    let fromMemberId: String
    let fromDisplayName: String
    let toMemberId: String
    let toDisplayName: String
    let amountIdr: Int64
}

struct GroupBalancesResponse: Codable, Sendable {
    let groupId: String
    let memberBalances: [MemberBalanceDTO]
    let simplifiedDebts: [SimplifiedDebtDTO]
}

enum GroupMemberStatus: String, Codable, Sendable {
    case active
    case pending
    case inactive
}

struct GroupMemberManagementDTO: Codable, Sendable, Identifiable, Hashable {
    var id: String { memberId }
    let memberId: String
    let groupId: String
    let userId: String?
    let displayName: String
    let role: GroupMemberRole
    let isGuest: Bool
    let isActive: Bool
    let status: GroupMemberStatus
    let avatarUrl: String?
    let netBalanceIdr: Int64
    let joinedAt: String
    let leftAt: String?
}

struct GroupMembersManagementResponse: Codable, Sendable {
    let groupId: String
    let members: [GroupMemberManagementDTO]
}

struct RemoveGroupMemberResponse: Codable, Sendable {
    let memberId: String
    let action: String
}

struct DeleteGroupResponse: Codable, Sendable {
    let deleted: Bool
    let groupId: String
    let deletedAt: String
}

// MARK: - Settlements

enum SettlementStatus: String, Codable, Sendable {
    case pending
    case confirmed
    case rejected
}

struct SettlementDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let groupId: String
    let fromMemberId: String
    let toMemberId: String
    let amountIdr: Int64
    let fromWalletId: String?
    let toWalletId: String?
    let status: SettlementStatus
    let note: String?
    let rejectionReason: String?
    let ocrExtractedAmountIdr: Int64?
    let ocrRawSnippet: String?
    let createdByUserId: String
    let confirmedByUserId: String?
    let confirmedAt: String?
    let createdAt: String
}

struct SettlementResponse: Codable, Sendable {
    let settlement: SettlementDTO
}

struct CreateSettlementRequest: Codable, Sendable {
    let fromMemberId: String?
    let toMemberId: String
    let amountIdr: Int64
    let fromWalletId: String?
    let toWalletId: String?
    let note: String?
    let ocrExtractedAmountIdr: Int64?
    let ocrRawSnippet: String?
}

struct ConfirmSettlementRequest: Codable, Sendable {
    let toWalletId: String?
}

struct RejectSettlementRequest: Codable, Sendable {
    let reason: String
}

struct AllocatedSplitDTO: Codable, Sendable, Identifiable {
    var id: String { splitId }
    let splitId: String
    let allocatedAmountIdr: Int64
    let newStatus: SplitStatus
}

struct ConfirmSettlementResponse: Codable, Sendable {
    let settlement: SettlementDTO
    let allocatedSplits: [AllocatedSplitDTO]
    let unallocatedAmountIdr: Int64
}

enum SettlementViewerRole: String, Codable, Sendable {
    case creditor
    case debtor
    case observer
}

struct GroupSettlementItemDTO: Codable, Sendable, Identifiable {
    var id: String { settlement.id }
    let settlement: SettlementDTO
    let fromDisplayName: String
    let toDisplayName: String
    let viewerRole: SettlementViewerRole
}

struct GroupSettlementsResponse: Codable, Sendable {
    let settlements: [GroupSettlementItemDTO]
}

struct MatchCandidateItemDTO: Codable, Sendable, Identifiable {
    var id: String { settlement.id }
    let settlement: SettlementDTO
    let groupName: String
    let fromDisplayName: String
    let toDisplayName: String
    let viewerRole: SettlementViewerRole
    let exactMatch: Bool
    let amountDiffIdr: Int64
}

struct MatchCandidatesResponse: Codable, Sendable {
    let queriedAmountIdr: Int64
    let exactMatches: [MatchCandidateItemDTO]
    let nearMatches: [MatchCandidateItemDTO]
}

// MARK: - Budgets (5-Bucket Planning v1.2)

enum CategoryBucket: String, Codable, CaseIterable, Sendable, Identifiable {
    case income
    case expense
    case bill
    case debt
    case savings

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .income: return "Pemasukan"
        case .expense: return "Pengeluaran"
        case .bill: return "Tagihan"
        case .debt: return "Utang / Cicilan"
        case .savings: return "Tabungan"
        }
    }

    var systemImage: String {
        switch self {
        case .income: return "arrow.down.left.circle.fill"
        case .expense: return "bag.fill"
        case .bill: return "bolt.fill"
        case .debt: return "creditcard.fill"
        case .savings: return "tray.full.fill"
        }
    }
}

enum BudgetStatus: String, Codable, Sendable {
    case onTrack = "on_track"
    case overBudget = "over_budget"

    var displayName: String {
        switch self {
        case .onTrack: return "Sesuai Rencana"
        case .overBudget: return "Melebihi Batas"
        }
    }
}

struct BucketSummaryDTO: Codable, Sendable, Identifiable, Hashable {
    var id: String { bucket.rawValue }
    let bucket: CategoryBucket
    let expectedIdr: Int64
    let actualIdr: Int64
    let remainingIdr: Int64
    let status: BudgetStatus
}

struct CategoryBudgetBreakdownDTO: Codable, Sendable, Identifiable, Hashable {
    var id: String { categoryId }
    let categoryId: String
    let categoryName: String
    let bucket: CategoryBucket
    let type: String
    let icon: String
    let colorHex: String
    let expectedIdr: Int64
    let actualIdr: Int64
    let remainingIdr: Int64
    let status: BudgetStatus
}

struct BudgetsSummaryResponse: Codable, Sendable {
    let month: String
    let rolloverBalanceIdr: Int64
    let totalExpectedExpenseIdr: Int64
    let totalActualExpenseIdr: Int64
    let totalRemainingExpenseIdr: Int64
    let personalBurdenLimitIdr: Int64
    let personalBurdenActualIdr: Int64
    let status: BudgetStatus
    let buckets: [BucketSummaryDTO]
    let categories: [CategoryBudgetBreakdownDTO]

    enum CodingKeys: String, CodingKey {
        case month
        case rolloverBalanceIdr
        case totalExpectedExpenseIdr
        case totalActualExpenseIdr
        case totalRemainingExpenseIdr
        case personalBurdenLimitIdr
        case personalBurdenActualIdr
        case status
        case buckets
        case categories
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        month = try container.decode(String.self, forKey: .month)
        rolloverBalanceIdr = try container.decode(Int64.self, forKey: .rolloverBalanceIdr)
        totalExpectedExpenseIdr = try container.decode(Int64.self, forKey: .totalExpectedExpenseIdr)
        totalActualExpenseIdr = try container.decode(Int64.self, forKey: .totalActualExpenseIdr)
        totalRemainingExpenseIdr = try container.decode(Int64.self, forKey: .totalRemainingExpenseIdr)
        status = try container.decode(BudgetStatus.self, forKey: .status)
        buckets = try container.decode([BucketSummaryDTO].self, forKey: .buckets)
        categories = try container.decode([CategoryBudgetBreakdownDTO].self, forKey: .categories)

        let derivedBurdenLimit = buckets
            .filter { $0.bucket == .expense || $0.bucket == .bill || $0.bucket == .debt }
            .reduce(Int64(0)) { $0 + $1.expectedIdr }
        let derivedBurdenActual = buckets
            .filter { $0.bucket == .expense || $0.bucket == .bill || $0.bucket == .debt }
            .reduce(Int64(0)) { $0 + $1.actualIdr }

        personalBurdenLimitIdr = try container.decodeIfPresent(Int64.self, forKey: .personalBurdenLimitIdr) ?? derivedBurdenLimit
        personalBurdenActualIdr = try container.decodeIfPresent(Int64.self, forKey: .personalBurdenActualIdr) ?? derivedBurdenActual
    }
}

struct UpsertBudgetItemRequest: Codable, Sendable {
    let categoryId: String
    let expectedAmountIdr: Int64
}

struct PutBudgetsRequest: Codable, Sendable {
    let month: String
    let items: [UpsertBudgetItemRequest]
}

// MARK: - Recurring Bills & Debt Tracker (v1.2)

enum RecurringBillType: String, Codable, CaseIterable, Sendable, Identifiable {
    case bill
    case debt

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bill: return "Tagihan"
        case .debt: return "Hutang / Cicilan"
        }
    }
}

enum RecurringBillMonthStatus: String, Codable, Sendable {
    case paid
    case unpaid
    case overdue

    var displayName: String {
        switch self {
        case .paid: return "Lunas"
        case .unpaid: return "Belum Lunas"
        case .overdue: return "Terlambat"
        }
    }
}

struct BillPaymentSummaryDTO: Codable, Sendable, Hashable {
    let id: String
    let monthKey: String
    let transactionId: String
    let paidAmountIdr: Int64
    let paidAt: String
}

struct RecurringBillDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let userId: String
    let categoryId: String
    let categoryName: String
    let walletId: String?
    let walletName: String?
    let title: String
    let billType: RecurringBillType
    let amountIdr: Int64
    let dueDay: Int
    let isActive: Bool
    let monthStatus: RecurringBillMonthStatus
    let payment: BillPaymentSummaryDTO?
    let createdAt: String
    let updatedAt: String
}

struct BillsListResponse: Codable, Sendable {
    let month: String
    let bills: [RecurringBillDTO]
}

struct BillMutationResponse: Codable, Sendable {
    let bill: RecurringBillDTO
}

struct DeleteBillResponse: Codable, Sendable {
    let deleted: Bool
    let id: String
}

struct CreateBillRequest: Codable, Sendable {
    let title: String
    let categoryId: String
    let walletId: String?
    let billType: RecurringBillType
    let amountIdr: Int64
    let dueDay: Int
}

struct UpdateBillRequest: Codable, Sendable {
    let title: String?
    let categoryId: String?
    let walletId: String?
    let billType: RecurringBillType?
    let amountIdr: Int64?
    let dueDay: Int?
    let isActive: Bool?
}

struct PayBillRequest: Codable, Sendable {
    let monthKey: String?
    let walletId: String?
    let amountIdr: Int64?
    let note: String?
}

struct PayBillResponse: Codable, Sendable {
    let payment: BillPaymentSummaryDTO
    let transaction: TransactionDTO
    let walletBalanceIdr: Int64
}

// MARK: - Monthly Top Spending Analytics (v1.2)

struct TopSpendingCategoryDTO: Codable, Sendable, Identifiable, Hashable {
    var id: String { categoryId ?? "uncategorized-\(categoryName)" }
    let categoryId: String?
    let categoryName: String
    let bucket: CategoryBucket
    let icon: String
    let colorHex: String
    let totalIdr: Int64
    let percentageBps: Int
}

struct MonthlyAnalyticsResponse: Codable, Sendable {
    let month: String
    let totalSpendingIdr: Int64
    let categories: [TopSpendingCategoryDTO]
}

// MARK: - Savings & Financial Goal Tracker (v1.3)

enum GoalStatus: String, Codable, CaseIterable, Sendable, Identifiable {
    case notStarted = "not_started"
    case inProgress = "in_progress"
    case completed
    case paused

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .notStarted: return "Belum Dimulai"
        case .inProgress: return "Berjalan"
        case .completed: return "Tercapai"
        case .paused: return "Dijeda"
        }
    }
}

struct GoalStepDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let goalId: String
    let title: String
    let isCompleted: Bool
    let sortOrder: Int
    let createdAt: String
}

struct GoalContributionDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let goalId: String
    let userId: String
    let transactionId: String?
    let walletId: String?
    let walletName: String?
    let amountIdr: Int64
    let note: String?
    let contributedAt: String
}

struct FinancialGoalDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let userId: String
    let areaOfLife: String
    let title: String
    let targetAmountIdr: Int64
    let currentAmountIdr: Int64
    let reward: String?
    let status: GoalStatus
    let deadlineDate: String?
    let walletId: String?
    let walletName: String?
    let progressBps: Int
    let steps: [GoalStepDTO]
    let contributions: [GoalContributionDTO]
    let createdAt: String
    let updatedAt: String
}

struct GoalsTrackerSummaryDTO: Codable, Sendable, Hashable {
    let monthlySavingTargetIdr: Int64
    let monthlySavingActualIdr: Int64
    let totalAccumulatedIdr: Int64
    let activeGoalsCount: Int
    let completedGoalsCount: Int
}

struct GoalsListResponse: Codable, Sendable {
    let month: String
    let summary: GoalsTrackerSummaryDTO
    let goals: [FinancialGoalDTO]
}

struct GoalMutationResponse: Codable, Sendable {
    let goal: FinancialGoalDTO
}

struct GoalStepMutationResponse: Codable, Sendable {
    let step: GoalStepDTO
}

struct DeleteGoalResourceResponse: Codable, Sendable {
    let deleted: Bool
    let id: String
}

struct CreateGoalStepItemRequest: Codable, Sendable {
    let title: String
    let sortOrder: Int?
}

struct CreateGoalRequest: Codable, Sendable {
    let areaOfLife: String
    let title: String
    let targetAmountIdr: Int64
    let reward: String?
    let status: GoalStatus?
    let deadlineDate: String?
    let walletId: String?
    let steps: [CreateGoalStepItemRequest]?
}

struct UpdateGoalRequest: Codable, Sendable {
    let areaOfLife: String?
    let title: String?
    let targetAmountIdr: Int64?
    let reward: String?
    let status: GoalStatus?
    let deadlineDate: String?
    let walletId: String?
}

struct CreateGoalStepRequest: Codable, Sendable {
    let title: String
    let sortOrder: Int?
}

struct UpdateGoalStepRequest: Codable, Sendable {
    let title: String?
    let isCompleted: Bool?
    let sortOrder: Int?
}

struct ContributeGoalRequest: Codable, Sendable {
    let amountIdr: Int64
    let walletId: String?
    let note: String?
    let idempotencyKey: String?
}

struct ContributeGoalResponse: Codable, Sendable {
    let goal: FinancialGoalDTO
    let contribution: GoalContributionDTO
    let transaction: TransactionDTO?
    let walletBalanceIdr: Int64?
    let idempotentReplay: Bool
}

// MARK: - Fase 3 (v2.0): Cloudflare R2 Uploads

struct PresignUploadRequest: Codable, Sendable {
    let contentType: String
    let sizeBytes: Int
    let filename: String?
}

struct PresignUploadResponse: Codable, Sendable {
    let uploadUrl: String
    let objectKey: String
    let publicUrl: String?
    let expiresInSeconds: Int
}

// MARK: - Fase 4 (v2.1): Transaction Detail & Itemized Split

struct NamedIdDTO: Codable, Sendable, Hashable {
    let id: String
    let name: String
}

struct TransactionPayerInfoDTO: Codable, Sendable, Hashable {
    let memberId: String?
    let displayName: String
}

struct PaymentAccountDetailsDTO: Codable, Sendable, Hashable {
    let rawText: String?
    let bankName: String?
    let accountNumber: String?
    let accountHolder: String?
}

struct TransactionItemDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let quantity: Int
    let unitPriceIdr: Int64
    let subtotalIdr: Int64
    let assignedMemberId: String?
    let assignedMemberName: String?
    let sortOrder: Int
}

struct TransactionSplitDetailDTO: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let creditorMemberId: String
    let creditorName: String
    let debtorMemberId: String
    let debtorName: String
    let owedAmountIdr: Int64
    let paidAmountIdr: Int64
    let status: SplitStatus
}

struct TransactionDetailResponse: Codable, Sendable {
    let transaction: TransactionDTO
    let group: NamedIdDTO?
    let wallet: NamedIdDTO?
    let category: NamedIdDTO?
    let payer: TransactionPayerInfoDTO
    let payerPaymentAccount: PaymentAccountDetailsDTO
    let items: [TransactionItemDTO]
    let splits: [TransactionSplitDetailDTO]
    let viewerMemberId: String?
    let canDelete: Bool?
    let canEdit: Bool?
}

struct UpdateTransactionRequest: Encodable, Sendable {
    let walletId: String?
    let categoryId: String?
    let totalAmountIdr: Int64?
    let note: String?
    let clearNote: Bool
    let receiptUrl: String?
    let occurredAt: String?
    let splitMethod: SplitMethod?
    let participantMemberIds: [String]?
    let exactAllocations: [ExactAllocationRequest]?
    let items: [TransactionItemInputRequest]?
    let clearItems: Bool

    enum CodingKeys: String, CodingKey {
        case walletId
        case categoryId
        case totalAmountIdr
        case note
        case receiptUrl
        case occurredAt
        case splitMethod
        case participantMemberIds
        case exactAllocations
        case items
    }

    init(
        walletId: String? = nil,
        categoryId: String? = nil,
        totalAmountIdr: Int64? = nil,
        note: String? = nil,
        clearNote: Bool = false,
        receiptUrl: String? = nil,
        occurredAt: String? = nil,
        splitMethod: SplitMethod? = nil,
        participantMemberIds: [String]? = nil,
        exactAllocations: [ExactAllocationRequest]? = nil,
        items: [TransactionItemInputRequest]? = nil,
        clearItems: Bool = false
    ) {
        self.walletId = walletId
        self.categoryId = categoryId
        self.totalAmountIdr = totalAmountIdr
        self.note = note
        self.clearNote = clearNote
        self.receiptUrl = receiptUrl
        self.occurredAt = occurredAt
        self.splitMethod = splitMethod
        self.participantMemberIds = participantMemberIds
        self.exactAllocations = exactAllocations
        self.items = items
        self.clearItems = clearItems
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(walletId, forKey: .walletId)
        try container.encodeIfPresent(categoryId, forKey: .categoryId)
        try container.encodeIfPresent(totalAmountIdr, forKey: .totalAmountIdr)
        if clearNote {
            try container.encodeNil(forKey: .note)
        } else {
            try container.encodeIfPresent(note, forKey: .note)
        }
        try container.encodeIfPresent(receiptUrl, forKey: .receiptUrl)
        try container.encodeIfPresent(occurredAt, forKey: .occurredAt)
        try container.encodeIfPresent(splitMethod, forKey: .splitMethod)
        try container.encodeIfPresent(participantMemberIds, forKey: .participantMemberIds)
        try container.encodeIfPresent(exactAllocations, forKey: .exactAllocations)
        if clearItems {
            try container.encodeNil(forKey: .items)
        } else {
            try container.encodeIfPresent(items, forKey: .items)
        }
    }
}

struct UpdateTransactionResponse: Codable, Sendable {
    let transaction: TransactionDTO
    let splits: [ExpenseSplitDTO]
    let walletBalanceIdr: Int64
}

struct DeleteTransactionResponse: Codable, Sendable {
    let deletedTransactionId: String
    let reversedWalletId: String
    let walletBalanceIdr: Int64
    let reversedToWalletId: String?
    let toWalletBalanceIdr: Int64?
    let reopenedBillMonthKey: String?
    let adjustedGoalId: String?
    let message: String
}

// MARK: - AI Receipt OCR

struct ParseReceiptRequest: Encodable, Sendable {
    let imageBase64: String
    let mimeType: String
    let categories: [String]?
}

struct ParsedReceiptItemDTO: Codable, Sendable, Hashable {
    let name: String
    let quantity: Int
    let unitPriceIdr: Int64
    let subtotalIdr: Int64
}

struct ParseReceiptResponse: Codable, Sendable {
    let totalAmountIdr: Int64
    let itemsSubtotalIdr: Int64
    let adjustmentIdr: Int64
    let transactionDate: String?
    let suggestedCategoryName: String?
    let items: [ParsedReceiptItemDTO]
    let parserSource: String
}

extension Notification.Name {
    static let kosFlowTransactionsDidChange = Notification.Name("kosFlowTransactionsDidChange")
}
