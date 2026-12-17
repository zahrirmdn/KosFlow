import Foundation

enum APIClientError: LocalizedError, Sendable {
    case invalidURL
    case unauthorized
    case serverError(statusCode: Int, code: String, message: String)
    case decodingError(String)
    case networkError(String)

    var isLikelyOffline: Bool {
        switch self {
        case .networkError:
            return true
        case .serverError(let statusCode, _, _):
            return [502, 503, 504].contains(statusCode)
        default:
            return false
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL server tidak valid."
        case .unauthorized:
            return "Sesi login tidak valid atau sudah berakhir. Silakan login kembali."
        case .serverError(_, _, let message):
            return message
        case .decodingError(let detail):
            return "Gagal memproses respons server: \(detail)"
        case .networkError(let detail):
            return "Koneksi gagal: \(detail)"
        }
    }
}

/// Async/await HTTP client backed by URLSession with >= 15s request timeout,
/// automatic cold-start retry (for Neon PostgreSQL wake-ups), Bearer JWT injection,
/// and Idempotency-Key headers on POST/PATCH requests.
final class APIClient: Sendable {
    static let shared = APIClient()
    static let baseURLDefaultsKey = "kosflow_api_base_url"
    static let defaultBaseURLString = AppConfig.apiBaseURL

    private let session: URLSession
    private let keychain: KeychainManager
    private let maxRetryAttempts = 3

    init(keychain: KeychainManager = .shared) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20 // >= 15s for Neon serverless cold start
        config.timeoutIntervalForResource = 45
        config.waitsForConnectivity = true
        self.session = URLSession(configuration: config)
        self.keychain = keychain
    }

    var baseURLString: String {
        let stored = UserDefaults.standard.string(forKey: Self.baseURLDefaultsKey)
        return Self.normalizeApiBaseURL(stored ?? Self.defaultBaseURLString)
    }

    func updateBaseURL(_ rawValue: String) {
        let normalized = Self.normalizeApiBaseURL(rawValue)
        if !normalized.isEmpty {
            UserDefaults.standard.set(normalized, forKey: Self.baseURLDefaultsKey)
        }
    }

    static func normalizeApiBaseURL(_ rawValue: String) -> String {
        var trimmed = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty {
            return defaultBaseURLString
        }
        if !trimmed.hasSuffix("/api/v1") {
            trimmed += "/api/v1"
        }
        return trimmed
    }

    // MARK: - Auth Endpoints

    func register(name: String, email: String, password: String) async throws -> AuthResponse {
        let payload = RegisterRequest(name: name, email: email, password: password)
        return try await request(
            method: "POST",
            path: "/auth/register",
            body: payload,
            requiresAuth: false
        )
    }

    func login(email: String, password: String) async throws -> AuthResponse {
        let payload = LoginRequest(email: email, password: password)
        return try await request(
            method: "POST",
            path: "/auth/login",
            body: payload,
            requiresAuth: false
        )
    }

    func loginWithApple(
        identityToken: String,
        fullName: String?,
        email: String?
    ) async throws -> AuthResponse {
        let payload = AppleAuthRequest(
            identityToken: identityToken,
            fullName: fullName,
            email: email
        )
        return try await request(
            method: "POST",
            path: "/auth/apple",
            body: payload,
            requiresAuth: false
        )
    }

    // MARK: - Wallets Endpoints

    func fetchWallets(includeArchived: Bool = false) async throws -> [WalletDTO] {
        let queryItems = includeArchived
            ? [URLQueryItem(name: "includeArchived", value: "true")]
            : []
        let response: WalletsResponse = try await request(
            method: "GET",
            path: "/wallets",
            queryItems: queryItems
        )
        return response.wallets
    }

    func createWallet(_ payload: CreateWalletRequest) async throws -> WalletDTO {
        let response: WalletResponse = try await request(
            method: "POST",
            path: "/wallets",
            body: payload
        )
        return response.wallet
    }

    func updateWallet(id: String, payload: UpdateWalletRequest) async throws -> WalletDTO {
        let response: WalletResponse = try await request(
            method: "PATCH",
            path: "/wallets/\(id)",
            body: payload
        )
        return response.wallet
    }

    // MARK: - Transactions & Dashboard Endpoints

    func fetchTransactions(
        type: TransactionType? = nil,
        walletId: String? = nil,
        groupId: String? = nil,
        limit: Int = 30
    ) async throws -> [TransactionDTO] {
        var queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if let type { queryItems.append(URLQueryItem(name: "type", value: type.rawValue)) }
        if let walletId { queryItems.append(URLQueryItem(name: "walletId", value: walletId)) }
        if let groupId { queryItems.append(URLQueryItem(name: "groupId", value: groupId)) }

        let response: TransactionsResponse = try await request(
            method: "GET",
            path: "/transactions",
            queryItems: queryItems
        )
        return response.transactions
    }

    func createTransaction(_ payload: CreateTransactionRequest) async throws -> CreateTransactionResponse {
        try await request(
            method: "POST",
            path: "/transactions",
            body: payload,
            idempotencyKey: payload.idempotencyKey ?? UUID().uuidString
        )
    }

    func fetchTransactionDetail(id: String) async throws -> TransactionDetailResponse {
        try await request(
            method: "GET",
            path: "/transactions/\(id)"
        )
    }

    func updateTransaction(id: String, payload: UpdateTransactionRequest) async throws -> UpdateTransactionResponse {
        try await request(
            method: "PATCH",
            path: "/transactions/\(id)",
            body: payload
        )
    }

    func deleteTransaction(id: String) async throws -> DeleteTransactionResponse {
        try await request(
            method: "DELETE",
            path: "/transactions/\(id)"
        )
    }

    func fetchDashboardSummary(month: String? = nil) async throws -> DashboardSummaryDTO {
        var queryItems: [URLQueryItem] = []
        if let month {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        return try await request(
            method: "GET",
            path: "/dashboard/summary",
            queryItems: queryItems
        )
    }

    // MARK: - Groups Endpoints

    func fetchGroups() async throws -> [GroupDTO] {
        let response: GroupsResponse = try await request(
            method: "GET",
            path: "/groups"
        )
        return response.groups
    }

    func createGroup(
        name: String,
        description: String?,
        displayName: String?
    ) async throws -> GroupMembershipResponse {
        try await request(
            method: "POST",
            path: "/groups",
            body: CreateGroupRequest(name: name, description: description, displayName: displayName)
        )
    }

    func joinGroup(inviteCode: String, displayName: String?) async throws -> GroupMembershipResponse {
        try await request(
            method: "POST",
            path: "/groups/join",
            body: JoinGroupRequest(inviteCode: inviteCode.uppercased(), displayName: displayName)
        )
    }

    func fetchGroupBalances(groupId: String) async throws -> GroupBalancesResponse {
        try await request(
            method: "GET",
            path: "/groups/\(groupId)/balances"
        )
    }

    func leaveGroup(groupId: String) async throws -> GroupMemberDTO {
        let response: MembershipResponse = try await request(
            method: "POST",
            path: "/groups/\(groupId)/leave",
            body: EmptyBody()
        )
        return response.membership
    }

    func addGuestMember(groupId: String, displayName: String) async throws -> GroupMemberDTO {
        let response: MembershipResponse = try await request(
            method: "POST",
            path: "/groups/\(groupId)/guests",
            body: AddGuestMemberRequest(displayName: displayName)
        )
        return response.membership
    }

    func fetchGroupMembers(groupId: String) async throws -> [GroupMemberManagementDTO] {
        let response: GroupMembersManagementResponse = try await request(
            method: "GET",
            path: "/groups/\(groupId)/members"
        )
        return response.members
    }

    func removeGroupMember(groupId: String, memberId: String) async throws -> RemoveGroupMemberResponse {
        try await request(
            method: "DELETE",
            path: "/groups/\(groupId)/members/\(memberId)"
        )
    }

    func deleteGroup(groupId: String) async throws -> DeleteGroupResponse {
        try await request(
            method: "DELETE",
            path: "/groups/\(groupId)"
        )
    }

    // MARK: - Settlements Endpoints

    func fetchGroupSettlements(groupId: String) async throws -> [GroupSettlementItemDTO] {
        let response: GroupSettlementsResponse = try await request(
            method: "GET",
            path: "/groups/\(groupId)/settlements"
        )
        return response.settlements
    }

    func createSettlement(
        groupId: String,
        payload: CreateSettlementRequest
    ) async throws -> SettlementDTO {
        let response: SettlementResponse = try await request(
            method: "POST",
            path: "/groups/\(groupId)/settlements",
            body: payload
        )
        return response.settlement
    }

    func confirmSettlement(
        settlementId: String,
        toWalletId: String? = nil
    ) async throws -> ConfirmSettlementResponse {
        try await request(
            method: "PATCH",
            path: "/settlements/\(settlementId)/confirm",
            body: ConfirmSettlementRequest(toWalletId: toWalletId)
        )
    }

    func rejectSettlement(
        settlementId: String,
        reason: String
    ) async throws -> SettlementDTO {
        let response: SettlementResponse = try await request(
            method: "PATCH",
            path: "/settlements/\(settlementId)/reject",
            body: RejectSettlementRequest(reason: reason)
        )
        return response.settlement
    }

    func matchSettlementCandidates(
        amountIdr: Int64,
        toleranceIdr: Int64 = 5000
    ) async throws -> MatchCandidatesResponse {
        try await request(
            method: "GET",
            path: "/settlements/match-candidates",
            queryItems: [
                URLQueryItem(name: "amountIdr", value: String(amountIdr)),
                URLQueryItem(name: "toleranceIdr", value: String(toleranceIdr)),
            ]
        )
    }

    // MARK: - Budgets Endpoints (v1.2)

    func fetchBudgets(month: String? = nil) async throws -> BudgetsSummaryResponse {
        var queryItems: [URLQueryItem] = []
        if let month {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        return try await request(
            method: "GET",
            path: "/budgets",
            queryItems: queryItems
        )
    }

    func updateBudgets(
        month: String,
        items: [UpsertBudgetItemRequest]
    ) async throws -> BudgetsSummaryResponse {
        try await request(
            method: "PUT",
            path: "/budgets",
            body: PutBudgetsRequest(month: month, items: items)
        )
    }

    // MARK: - Recurring Bills Endpoints (v1.2)

    func fetchBills(month: String? = nil) async throws -> BillsListResponse {
        var queryItems: [URLQueryItem] = []
        if let month {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        return try await request(
            method: "GET",
            path: "/bills",
            queryItems: queryItems
        )
    }

    func createBill(_ payload: CreateBillRequest) async throws -> RecurringBillDTO {
        let response: BillMutationResponse = try await request(
            method: "POST",
            path: "/bills",
            body: payload
        )
        return response.bill
    }

    func updateBill(id: String, payload: UpdateBillRequest) async throws -> RecurringBillDTO {
        let response: BillMutationResponse = try await request(
            method: "PATCH",
            path: "/bills/\(id)",
            body: payload
        )
        return response.bill
    }

    func deleteBill(id: String) async throws {
        let _: DeleteBillResponse = try await request(
            method: "DELETE",
            path: "/bills/\(id)"
        )
    }

    func payBill(id: String, payload: PayBillRequest) async throws -> PayBillResponse {
        try await request(
            method: "POST",
            path: "/bills/\(id)/pay",
            body: payload
        )
    }

    // MARK: - Analytics Endpoints (v1.2)

    func fetchMonthlyAnalytics(month: String? = nil) async throws -> MonthlyAnalyticsResponse {
        var queryItems: [URLQueryItem] = []
        if let month {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        return try await request(
            method: "GET",
            path: "/analytics/monthly",
            queryItems: queryItems
        )
    }

    // MARK: - Savings & Goals Endpoints (v1.3)

    func fetchGoals(month: String? = nil) async throws -> GoalsListResponse {
        var queryItems: [URLQueryItem] = []
        if let month {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        return try await request(
            method: "GET",
            path: "/goals",
            queryItems: queryItems
        )
    }

    func createGoal(_ payload: CreateGoalRequest) async throws -> FinancialGoalDTO {
        let response: GoalMutationResponse = try await request(
            method: "POST",
            path: "/goals",
            body: payload
        )
        return response.goal
    }

    func updateGoal(id: String, payload: UpdateGoalRequest) async throws -> FinancialGoalDTO {
        let response: GoalMutationResponse = try await request(
            method: "PATCH",
            path: "/goals/\(id)",
            body: payload
        )
        return response.goal
    }

    func deleteGoal(id: String) async throws {
        let _: DeleteGoalResourceResponse = try await request(
            method: "DELETE",
            path: "/goals/\(id)"
        )
    }

    func createGoalStep(goalId: String, payload: CreateGoalStepRequest) async throws -> GoalStepDTO {
        let response: GoalStepMutationResponse = try await request(
            method: "POST",
            path: "/goals/\(goalId)/steps",
            body: payload
        )
        return response.step
    }

    func updateGoalStep(
        goalId: String,
        stepId: String,
        payload: UpdateGoalStepRequest
    ) async throws -> GoalStepDTO {
        let response: GoalStepMutationResponse = try await request(
            method: "PATCH",
            path: "/goals/\(goalId)/steps/\(stepId)",
            body: payload
        )
        return response.step
    }

    func deleteGoalStep(goalId: String, stepId: String) async throws {
        let _: DeleteGoalResourceResponse = try await request(
            method: "DELETE",
            path: "/goals/\(goalId)/steps/\(stepId)"
        )
    }

    func contributeToGoal(
        goalId: String,
        payload: ContributeGoalRequest
    ) async throws -> ContributeGoalResponse {
        try await request(
            method: "POST",
            path: "/goals/\(goalId)/contribute",
            body: payload,
            idempotencyKey: payload.idempotencyKey ?? UUID().uuidString
        )
    }

    // MARK: - Fase 3 (v2.0): Profile, Account Deletion, R2 Presign

    func fetchMe() async throws -> UserDTO {
        try await request(method: "GET", path: "/auth/me")
    }

    func updateMe(_ payload: UpdateMeRequest) async throws -> UserDTO {
        try await request(method: "PATCH", path: "/auth/me", body: payload)
    }

    func changePassword(_ payload: ChangePasswordRequest) async throws -> ChangePasswordResponse {
        try await request(method: "POST", path: "/auth/change-password", body: payload)
    }

    func deleteAccount() async throws -> DeleteAccountResponse {
        try await request(method: "DELETE", path: "/auth/account")
    }

    func presignUpload(
        contentType: String,
        sizeBytes: Int,
        filename: String?
    ) async throws -> PresignUploadResponse {
        try await request(
            method: "POST",
            path: "/uploads/presign",
            body: PresignUploadRequest(
                contentType: contentType,
                sizeBytes: sizeBytes,
                filename: filename
            )
        )
    }

    // MARK: - AI Receipt OCR Endpoint

    func parseReceipt(
        imageData: Data,
        mimeType: String = "image/jpeg",
        categories: [String]? = nil
    ) async throws -> ParseReceiptResponse {
        let payload = ParseReceiptRequest(
            imageBase64: imageData.base64EncodedString(),
            mimeType: mimeType,
            categories: categories
        )
        return try await request(
            method: "POST",
            path: "/ocr/parse-receipt",
            body: payload,
            timeoutInterval: 8,
            allowRetry: false
        )
    }

    // MARK: - Core Request Engine

    private struct EmptyBody: Codable, Sendable {}

    private func request<Response: Decodable>(
        method: String,
        path: String,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true,
        timeoutInterval: TimeInterval = 20,
        allowRetry: Bool = true
    ) async throws -> Response {
        try await performRequest(
            method: method,
            path: path,
            queryItems: queryItems,
            bodyData: nil,
            requiresAuth: requiresAuth,
            idempotencyKey: nil,
            timeoutInterval: timeoutInterval,
            allowRetry: allowRetry
        )
    }

    private func request<Body: Encodable, Response: Decodable>(
        method: String,
        path: String,
        queryItems: [URLQueryItem] = [],
        body: Body,
        requiresAuth: Bool = true,
        idempotencyKey: String? = nil,
        timeoutInterval: TimeInterval = 20,
        allowRetry: Bool = true
    ) async throws -> Response {
        let encoder = JSONEncoder()
        let data = try encoder.encode(body)
        return try await performRequest(
            method: method,
            path: path,
            queryItems: queryItems,
            bodyData: data,
            requiresAuth: requiresAuth,
            idempotencyKey: idempotencyKey,
            timeoutInterval: timeoutInterval,
            allowRetry: allowRetry
        )
    }

    private func performRequest<Response: Decodable>(
        method: String,
        path: String,
        queryItems: [URLQueryItem],
        bodyData: Data?,
        requiresAuth: Bool,
        idempotencyKey: String?,
        timeoutInterval: TimeInterval = 20,
        allowRetry: Bool = true
    ) async throws -> Response {
        guard var components = URLComponents(string: baseURLString + path) else {
            throw APIClientError.invalidURL
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw APIClientError.invalidURL
        }

        // Reuse one stable Idempotency-Key across retries for POST / PATCH requests.
        let stableIdempotencyKey: String? =
            (method == "POST" || method == "PATCH") ? (idempotencyKey ?? UUID().uuidString) : nil

        var lastError: Error?
        let attempts = allowRetry ? maxRetryAttempts : 1

        for attempt in 1...attempts {
            var urlRequest = URLRequest(url: url)
            urlRequest.httpMethod = method
            urlRequest.timeoutInterval = timeoutInterval
            urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")

            if let bodyData {
                urlRequest.httpBody = bodyData
                urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }

            if let stableIdempotencyKey {
                urlRequest.setValue(stableIdempotencyKey, forHTTPHeaderField: "Idempotency-Key")
            }

            if requiresAuth {
                guard let token = keychain.getAccessToken(), !token.isEmpty else {
                    throw APIClientError.unauthorized
                }
                urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }

            do {
                let (data, response) = try await session.data(for: urlRequest)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw APIClientError.networkError("Respons HTTP tidak valid.")
                }

                // Retry transient gateway / Neon cold-start errors (502, 503, 504),
                // but do not retry deterministic 503 StorageNotConfigured.
                if [502, 503, 504].contains(httpResponse.statusCode), attempt < attempts {
                    if httpResponse.statusCode == 503,
                       let apiErr = try? JSONDecoder().decode(APIErrorResponse.self, from: data),
                       apiErr.error == "StorageNotConfigured" {
                        throw APIClientError.serverError(
                            statusCode: httpResponse.statusCode,
                            code: apiErr.error,
                            message: apiErr.message
                        )
                    }
                    try await Task.sleep(for: .milliseconds(800 * attempt))
                    continue
                }

                if httpResponse.statusCode == 401 {
                    throw APIClientError.unauthorized
                }

                guard (200...299).contains(httpResponse.statusCode) else {
                    if let apiErr = try? JSONDecoder().decode(APIErrorResponse.self, from: data) {
                        throw APIClientError.serverError(
                            statusCode: httpResponse.statusCode,
                            code: apiErr.error,
                            message: apiErr.message
                        )
                    }
                    throw APIClientError.serverError(
                        statusCode: httpResponse.statusCode,
                        code: "HTTPError",
                        message: "Permintaan gagal dengan status \(httpResponse.statusCode)."
                    )
                }

                do {
                    return try JSONDecoder().decode(Response.self, from: data)
                } catch {
                    throw APIClientError.decodingError(error.localizedDescription)
                }
            } catch let error as APIClientError {
                throw error
            } catch {
                lastError = error
                if shouldRetryNetworkError(error), attempt < attempts {
                    try await Task.sleep(for: .milliseconds(800 * attempt))
                    continue
                }
                throw APIClientError.networkError(error.localizedDescription)
            }
        }

        throw APIClientError.networkError(lastError?.localizedDescription ?? "Timeout")
    }

    private func shouldRetryNetworkError(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut, .cannotConnectToHost, .networkConnectionLost, .cannotFindHost:
            return true
        default:
            return false
        }
    }
}
