import Foundation

enum APIClientError: LocalizedError, Sendable {
    case invalidURL
    case unauthorized
    case serverError(statusCode: Int, code: String, message: String)
    case decodingError(String)
    case networkError(String)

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
    static let defaultBaseURLString = "http://localhost:3000"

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
        UserDefaults.standard.string(forKey: Self.baseURLDefaultsKey) ?? Self.defaultBaseURLString
    }

    func updateBaseURL(_ rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !trimmed.isEmpty {
            UserDefaults.standard.set(trimmed, forKey: Self.baseURLDefaultsKey)
        }
    }

    // MARK: - Auth Endpoints

    func register(name: String, email: String, password: String) async throws -> AuthResponse {
        let payload = RegisterRequest(name: name, email: email, password: password)
        return try await request(
            method: "POST",
            path: "/api/v1/auth/register",
            body: payload,
            requiresAuth: false
        )
    }

    func login(email: String, password: String) async throws -> AuthResponse {
        let payload = LoginRequest(email: email, password: password)
        return try await request(
            method: "POST",
            path: "/api/v1/auth/login",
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
            path: "/api/v1/auth/apple",
            body: payload,
            requiresAuth: false
        )
    }

    // MARK: - Wallets Endpoints

    func fetchWallets() async throws -> [WalletDTO] {
        let response: WalletsResponse = try await request(
            method: "GET",
            path: "/api/v1/wallets"
        )
        return response.wallets
    }

    func createWallet(_ payload: CreateWalletRequest) async throws -> WalletDTO {
        let response: WalletResponse = try await request(
            method: "POST",
            path: "/api/v1/wallets",
            body: payload
        )
        return response.wallet
    }

    func updateWallet(id: String, payload: UpdateWalletRequest) async throws -> WalletDTO {
        let response: WalletResponse = try await request(
            method: "PATCH",
            path: "/api/v1/wallets/\(id)",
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
            path: "/api/v1/transactions",
            queryItems: queryItems
        )
        return response.transactions
    }

    func createTransaction(_ payload: CreateTransactionRequest) async throws -> CreateTransactionResponse {
        try await request(
            method: "POST",
            path: "/api/v1/transactions",
            body: payload,
            idempotencyKey: payload.idempotencyKey ?? UUID().uuidString
        )
    }

    func fetchDashboardSummary(month: String? = nil) async throws -> DashboardSummaryDTO {
        var queryItems: [URLQueryItem] = []
        if let month {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        return try await request(
            method: "GET",
            path: "/api/v1/dashboard/summary",
            queryItems: queryItems
        )
    }

    // MARK: - Groups Endpoints

    func fetchGroups() async throws -> [GroupDTO] {
        let response: GroupsResponse = try await request(
            method: "GET",
            path: "/api/v1/groups"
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
            path: "/api/v1/groups",
            body: CreateGroupRequest(name: name, description: description, displayName: displayName)
        )
    }

    func joinGroup(inviteCode: String, displayName: String?) async throws -> GroupMembershipResponse {
        try await request(
            method: "POST",
            path: "/api/v1/groups/join",
            body: JoinGroupRequest(inviteCode: inviteCode.uppercased(), displayName: displayName)
        )
    }

    func fetchGroupBalances(groupId: String) async throws -> GroupBalancesResponse {
        try await request(
            method: "GET",
            path: "/api/v1/groups/\(groupId)/balances"
        )
    }

    func leaveGroup(groupId: String) async throws -> GroupMemberDTO {
        let response: MembershipResponse = try await request(
            method: "POST",
            path: "/api/v1/groups/\(groupId)/leave",
            body: EmptyBody()
        )
        return response.membership
    }

    func addGuestMember(groupId: String, displayName: String) async throws -> GroupMemberDTO {
        let response: MembershipResponse = try await request(
            method: "POST",
            path: "/api/v1/groups/\(groupId)/guests",
            body: AddGuestMemberRequest(displayName: displayName)
        )
        return response.membership
    }

    // MARK: - Settlements Endpoints

    func createSettlement(
        groupId: String,
        payload: CreateSettlementRequest
    ) async throws -> SettlementDTO {
        let response: SettlementResponse = try await request(
            method: "POST",
            path: "/api/v1/groups/\(groupId)/settlements",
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
            path: "/api/v1/settlements/\(settlementId)/confirm",
            body: ConfirmSettlementRequest(toWalletId: toWalletId)
        )
    }

    func matchSettlementCandidates(
        amountIdr: Int64,
        toleranceIdr: Int64 = 5000
    ) async throws -> MatchCandidatesResponse {
        try await request(
            method: "GET",
            path: "/api/v1/settlements/match-candidates",
            queryItems: [
                URLQueryItem(name: "amountIdr", value: String(amountIdr)),
                URLQueryItem(name: "toleranceIdr", value: String(toleranceIdr)),
            ]
        )
    }

    // MARK: - Core Request Engine

    private struct EmptyBody: Codable, Sendable {}

    private func request<Response: Decodable>(
        method: String,
        path: String,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> Response {
        try await performRequest(
            method: method,
            path: path,
            queryItems: queryItems,
            bodyData: nil,
            requiresAuth: requiresAuth,
            idempotencyKey: nil
        )
    }

    private func request<Body: Encodable, Response: Decodable>(
        method: String,
        path: String,
        queryItems: [URLQueryItem] = [],
        body: Body,
        requiresAuth: Bool = true,
        idempotencyKey: String? = nil
    ) async throws -> Response {
        let encoder = JSONEncoder()
        let data = try encoder.encode(body)
        return try await performRequest(
            method: method,
            path: path,
            queryItems: queryItems,
            bodyData: data,
            requiresAuth: requiresAuth,
            idempotencyKey: idempotencyKey
        )
    }

    private func performRequest<Response: Decodable>(
        method: String,
        path: String,
        queryItems: [URLQueryItem],
        bodyData: Data?,
        requiresAuth: Bool,
        idempotencyKey: String?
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

        for attempt in 1...maxRetryAttempts {
            var urlRequest = URLRequest(url: url)
            urlRequest.httpMethod = method
            urlRequest.timeoutInterval = 20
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

                // Retry transient gateway / Neon cold-start errors (502, 503, 504)
                if [502, 503, 504].contains(httpResponse.statusCode), attempt < maxRetryAttempts {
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
                if shouldRetryNetworkError(error), attempt < maxRetryAttempts {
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
