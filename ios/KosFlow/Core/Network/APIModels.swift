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
    let createdAt: String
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
    let balanceIdr: Int64
    let isDefault: Bool
    let isArchived: Bool
    let createdAt: String
    let updatedAt: String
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
    let initialBalanceIdr: Int64
    let isDefault: Bool
}

struct UpdateWalletRequest: Codable, Sendable {
    let name: String?
    let type: WalletType?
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

struct CreateTransactionRequest: Codable, Sendable {
    let type: TransactionType
    let walletId: String?
    let useDefaultWallet: Bool
    let toWalletId: String?
    let categoryId: String?
    let groupId: String?
    let totalAmountIdr: Int64
    let note: String?
    let source: TransactionSource
    let idempotencyKey: String?
    let occurredAt: String?
    let splitMethod: SplitMethod?
    let participantMemberIds: [String]?
    let exactAllocations: [ExactAllocationRequest]?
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
    let netCashflowIdr: Int64
    let totalReceivableIdr: Int64
    let totalPayableIdr: Int64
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
