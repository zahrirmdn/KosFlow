import Foundation
import Observation

@Observable
@MainActor
final class GroupsViewModel {
    var groups: [GroupDTO] = []
    var memberCounts: [String: Int] = [:]
    var isLoading: Bool = false
    var errorMessage: String?

    func loadGroups() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let fetchedGroups = try await APIClient.shared.fetchGroups()
            groups = fetchedGroups
            memberCounts = await fetchMemberCounts(for: fetchedGroups)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func fetchMemberCounts(for groups: [GroupDTO]) async -> [String: Int] {
        guard !groups.isEmpty else { return [:] }
        return await withTaskGroup(of: (String, Int?).self) { taskGroup in
            for group in groups {
                taskGroup.addTask {
                    let balances = try? await APIClient.shared.fetchGroupBalances(groupId: group.id)
                    let activeCount = balances?.memberBalances.filter(\.isActive).count
                    return (group.id, activeCount)
                }
            }
            var counts: [String: Int] = [:]
            for await (groupId, count) in taskGroup {
                if let count {
                    counts[groupId] = count
                }
            }
            return counts
        }
    }

    func createGroup(name: String, description: String?, displayName: String?) async -> GroupDTO? {
        errorMessage = nil
        do {
            let response = try await APIClient.shared.createGroup(
                name: name,
                description: description?.isEmpty == true ? nil : description,
                displayName: displayName?.isEmpty == true ? nil : displayName
            )
            await loadGroups()
            return response.group
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func joinGroup(inviteCode: String, displayName: String?) async -> GroupDTO? {
        errorMessage = nil
        do {
            let response = try await APIClient.shared.joinGroup(
                inviteCode: inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                displayName: displayName?.isEmpty == true ? nil : displayName
            )
            await loadGroups()
            return response.group
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

@Observable
@MainActor
final class GroupDetailViewModel {
    let group: GroupDTO
    var balances: GroupBalancesResponse?
    var managedMembers: [GroupMemberManagementDTO] = []
    var settlements: [GroupSettlementItemDTO] = []
    var groupTransactions: [TransactionDTO] = []
    var transactionDetailsById: [String: TransactionDetailResponse] = [:]
    var wallets: [WalletDTO] = []
    var isLoading: Bool = false
    var errorMessage: String?
    var successMessage: String?

    init(group: GroupDTO) {
        self.group = group
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let balancesTask = APIClient.shared.fetchGroupBalances(groupId: group.id)
            async let settlementsTask = APIClient.shared.fetchGroupSettlements(groupId: group.id)
            async let walletsTask = APIClient.shared.fetchWallets()
            async let txTask = APIClient.shared.fetchTransactions(groupId: group.id, limit: 30)
            let (fetchedBalances, fetchedSettlements, fetchedWallets, fetchedTxs) = try await (
                balancesTask,
                settlementsTask,
                walletsTask,
                txTask
            )
            balances = fetchedBalances
            settlements = fetchedSettlements
            wallets = fetchedWallets
            groupTransactions = fetchedTxs
        } catch {
            errorMessage = error.localizedDescription
        }

        await loadGroupTransactionDetails(for: Array(groupTransactions.prefix(10)))
    }

    private func loadGroupTransactionDetails(for txs: [TransactionDTO]) async {
        guard !txs.isEmpty else { return }
        let fetched = await withTaskGroup(of: (String, TransactionDetailResponse?).self) { group in
            for tx in txs {
                group.addTask {
                    let detail = try? await APIClient.shared.fetchTransactionDetail(id: tx.id)
                    return (tx.id, detail)
                }
            }
            var result: [String: TransactionDetailResponse] = [:]
            for await (id, detail) in group {
                if let detail {
                    result[id] = detail
                }
            }
            return result
        }
        for (id, detail) in fetched {
            transactionDetailsById[id] = detail
        }
    }

    func addGuestMember(displayName: String) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.addGuestMember(groupId: group.id, displayName: displayName)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func createGroupSplitExpense(
        walletId: String,
        totalAmountIdr: Int64,
        note: String?,
        receiptUrl: String? = nil,
        occurredAt: Date? = nil,
        splitMethod: SplitMethod,
        participantMemberIds: [String],
        exactAllocations: [ExactAllocationRequest],
        items: [TransactionItemInputRequest]? = nil
    ) async -> Bool {
        errorMessage = nil
        do {
            let occurredAtISO: String? = occurredAt.map { date in
                let f = ISO8601DateFormatter()
                f.formatOptions = [.withInternetDateTime]
                return f.string(from: date)
            }
            let request = CreateTransactionRequest(
                type: .groupSplit,
                walletId: walletId,
                useDefaultWallet: false,
                toWalletId: nil,
                categoryId: nil,
                groupId: group.id,
                totalAmountIdr: totalAmountIdr,
                note: note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true ? nil : note?.trimmingCharacters(in: .whitespacesAndNewlines),
                receiptUrl: receiptUrl,
                source: .app,
                idempotencyKey: UUID().uuidString,
                occurredAt: occurredAtISO,
                splitMethod: splitMethod,
                participantMemberIds: splitMethod == .equal ? participantMemberIds : nil,
                exactAllocations: splitMethod == .exact ? exactAllocations : nil,
                items: (items?.isEmpty == false) ? items : nil
            )
            _ = try await APIClient.shared.createTransaction(request)
            await load()
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            successMessage = "Patungan berhasil dicatat."
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func updateGroupSplitExpense(
        transactionId: String,
        walletId: String,
        totalAmountIdr: Int64,
        note: String?,
        receiptUrl: String? = nil,
        occurredAt: Date? = nil,
        splitMethod: SplitMethod,
        participantMemberIds: [String],
        exactAllocations: [ExactAllocationRequest],
        items: [TransactionItemInputRequest]? = nil
    ) async -> Bool {
        errorMessage = nil
        do {
            let occurredAtISO: String? = occurredAt.map { date in
                let f = ISO8601DateFormatter()
                f.formatOptions = [.withInternetDateTime]
                return f.string(from: date)
            }
            let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let payload = UpdateTransactionRequest(
                walletId: walletId,
                totalAmountIdr: totalAmountIdr,
                note: trimmedNote.isEmpty ? nil : trimmedNote,
                clearNote: trimmedNote.isEmpty,
                receiptUrl: receiptUrl,
                occurredAt: occurredAtISO,
                splitMethod: splitMethod,
                participantMemberIds: splitMethod == .equal ? participantMemberIds : nil,
                exactAllocations: splitMethod == .exact ? exactAllocations : nil,
                items: (items?.isEmpty == false) ? items : nil,
                clearItems: items?.isEmpty ?? true
            )
            _ = try await APIClient.shared.updateTransaction(id: transactionId, payload: payload)
            await load()
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            successMessage = "Patungan berhasil diperbarui."
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func createSettlement(
        fromMemberId: String?,
        toMemberId: String,
        amountIdr: Int64,
        fromWalletId: String?,
        note: String?,
        ocrExtractedAmountIdr: Int64?,
        ocrRawSnippet: String?
    ) async -> SettlementDTO? {
        errorMessage = nil
        do {
            let settlement = try await APIClient.shared.createSettlement(
                groupId: group.id,
                payload: CreateSettlementRequest(
                    fromMemberId: fromMemberId,
                    toMemberId: toMemberId,
                    amountIdr: amountIdr,
                    fromWalletId: fromWalletId,
                    toWalletId: nil,
                    note: note?.isEmpty == true ? nil : note,
                    ocrExtractedAmountIdr: ocrExtractedAmountIdr,
                    ocrRawSnippet: ocrRawSnippet
                )
            )
            await load()
            successMessage = "Pengajuan pelunasan dibuat (menunggu konfirmasi kreditur)."
            return settlement
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func confirmSettlement(settlementId: String, toWalletId: String?) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.confirmSettlement(
                settlementId: settlementId,
                toWalletId: toWalletId
            )
            await load()
            successMessage = "Pelunasan berhasil dikonfirmasi."
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func rejectSettlement(settlementId: String, reason: String) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.rejectSettlement(
                settlementId: settlementId,
                reason: reason.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            await load()
            successMessage = "Pengajuan pelunasan ditolak."
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func leaveGroup() async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.leaveGroup(groupId: group.id)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func loadManagedMembers() async -> String? {
        do {
            managedMembers = try await APIClient.shared.fetchGroupMembers(groupId: group.id)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func removeMember(memberId: String) async -> (removed: Bool, errorMessage: String?) {
        do {
            _ = try await APIClient.shared.removeGroupMember(groupId: group.id, memberId: memberId)
            await load()
            _ = await loadManagedMembers()
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return (true, nil)
        } catch {
            return (false, error.localizedDescription)
        }
    }

    func deleteGroup() async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.deleteGroup(groupId: group.id)
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func buildShareSummaryText(paymentAccountInfo: String) -> String {
        var lines: [String] = [
            "*Tagihan Patungan KosFlow — \(group.name)*",
            "Kode Grup: \(group.inviteCode)",
            "",
        ]

        let debts = balances?.simplifiedDebts ?? []
        if debts.isEmpty {
            lines.append("Semua saldo anggota sudah lunas (Rp0).")
        } else {
            lines.append("*Ringkasan Transfer Paling Ringkas:*")
            for debt in debts {
                lines.append("• \(debt.fromDisplayName) → \(debt.toDisplayName): \(IDRFormatter.format(debt.amountIdr))")
            }
        }

        let trimmedAccount = paymentAccountInfo.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAccount.isEmpty {
            lines.append("")
            lines.append("*Rekening / E-Wallet Tujuan:*")
            lines.append(trimmedAccount)
        }

        lines.append("")
        lines.append("_Dikirim dari KosFlow_")
        return lines.joined(separator: "\n")
    }
}
