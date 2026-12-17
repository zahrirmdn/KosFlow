import {
  createContext,
  createElement,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { ApiClientError, kosFlowApi } from '../lib/api';
import { getCachedJson, setCachedJson } from '../lib/cache';
import type {
  BillsListResponse,
  BudgetsSummaryResponse,
  CategoryBudgetItem,
  CreateTransactionRequest,
  CreateTransactionResponse,
  CreateWalletRequest,
  DashboardSummaryResponse,
  DeleteTransactionResponse,
  FinancialGoalDTO,
  GoalsListResponse,
  RecurringBillDTO,
  TransactionDTO,
  UpdateTransactionRequest,
  UpdateTransactionResponse,
  UpdateWalletRequest,
  WalletDTO,
} from '../lib/types';
import { useAuthStore } from './authStore';

const FINANCE_CACHE_KEY = 'finance_snapshot_v1';

interface FinanceCacheSnapshot {
  summary: DashboardSummaryResponse | null;
  wallets: WalletDTO[];
  transactions: TransactionDTO[];
  budgets: BudgetsSummaryResponse | null;
  bills?: BillsListResponse | null;
  goals?: GoalsListResponse | null;
}

interface FinanceContextValue {
  summary: DashboardSummaryResponse | null;
  wallets: WalletDTO[];
  archivedWallets: WalletDTO[];
  allWallets: WalletDTO[];
  transactions: TransactionDTO[];
  budgets: BudgetsSummaryResponse | null;
  billsData: BillsListResponse | null;
  bills: RecurringBillDTO[];
  goalsData: GoalsListResponse | null;
  goals: FinancialGoalDTO[];
  categories: CategoryBudgetItem[];
  walletById: Map<string, WalletDTO>;
  categoryById: Map<string, CategoryBudgetItem>;
  isLoading: boolean;
  isRefreshing: boolean;
  isOfflineFallback: boolean;
  errorMessage: string | null;
  refreshAll: (options?: { silent?: boolean }) => Promise<void>;
  createWallet: (payload: CreateWalletRequest) => Promise<WalletDTO>;
  updateWallet: (id: string, payload: UpdateWalletRequest) => Promise<WalletDTO>;
  createTransaction: (
    payload: CreateTransactionRequest,
    idempotencyKey?: string
  ) => Promise<CreateTransactionResponse>;
  updateTransaction: (
    id: string,
    payload: UpdateTransactionRequest
  ) => Promise<UpdateTransactionResponse>;
  deleteTransaction: (id: string) => Promise<DeleteTransactionResponse>;
}

const FinanceContext = createContext<FinanceContextValue | null>(null);

export function FinanceProvider({ children }: { children: ReactNode }) {
  const { isAuthenticated, user } = useAuthStore();
  const initialCache = useMemo(
    () => (isAuthenticated ? getCachedJson<FinanceCacheSnapshot>(FINANCE_CACHE_KEY) : null),
    [isAuthenticated]
  );

  const [summary, setSummary] = useState<DashboardSummaryResponse | null>(
    () => initialCache?.summary ?? null
  );
  const [allWallets, setAllWallets] = useState<WalletDTO[]>(
    () => initialCache?.wallets ?? []
  );
  const [transactions, setTransactions] = useState<TransactionDTO[]>(
    () => initialCache?.transactions ?? []
  );
  const [budgets, setBudgets] = useState<BudgetsSummaryResponse | null>(
    () => initialCache?.budgets ?? null
  );
  const [billsData, setBillsData] = useState<BillsListResponse | null>(
    () => initialCache?.bills ?? null
  );
  const [goalsData, setGoalsData] = useState<GoalsListResponse | null>(
    () => initialCache?.goals ?? null
  );
  const [isLoading, setIsLoading] = useState<boolean>(
    () => isAuthenticated && !initialCache
  );
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [isOfflineFallback, setIsOfflineFallback] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const hasDataRef = useRef(Boolean(initialCache));
  useEffect(() => {
    hasDataRef.current = Boolean(summary || allWallets.length > 0 || transactions.length > 0);
  }, [summary, allWallets.length, transactions.length]);

  const refreshAll = useCallback(
    async (options?: { silent?: boolean }) => {
      if (!isAuthenticated) return;

      if (!options?.silent && !hasDataRef.current) {
        setIsLoading(true);
      }
      setIsRefreshing(true);
      setErrorMessage(null);

      try {
        const [
          fetchedSummary,
          fetchedWallets,
          fetchedTransactions,
          fetchedBudgets,
          fetchedBills,
          fetchedGoals,
        ] = await Promise.all([
          kosFlowApi.getDashboardSummary(),
          kosFlowApi.getWallets(true),
          kosFlowApi.getTransactions({ limit: 50 }),
          kosFlowApi.getBudgets(),
          kosFlowApi.getBills().catch(() => null),
          kosFlowApi.getGoals().catch(() => null),
        ]);

        setSummary(fetchedSummary);
        setAllWallets(fetchedWallets);
        setTransactions(fetchedTransactions);
        setBudgets(fetchedBudgets);
        if (fetchedBills) setBillsData(fetchedBills);
        if (fetchedGoals) setGoalsData(fetchedGoals);
        setIsOfflineFallback(false);

        setCachedJson<FinanceCacheSnapshot>(FINANCE_CACHE_KEY, {
          summary: fetchedSummary,
          wallets: fetchedWallets,
          transactions: fetchedTransactions,
          budgets: fetchedBudgets,
          bills: fetchedBills,
          goals: fetchedGoals,
        });
      } catch (err) {
        const cached = getCachedJson<FinanceCacheSnapshot>(FINANCE_CACHE_KEY);
        if (err instanceof ApiClientError && err.isLikelyOffline && cached) {
          setSummary(cached.summary);
          setAllWallets(cached.wallets);
          setTransactions(cached.transactions);
          setBudgets(cached.budgets);
          setBillsData(cached.bills ?? null);
          setGoalsData(cached.goals ?? null);
          setIsOfflineFallback(true);
        } else if (err instanceof ApiClientError) {
          setErrorMessage(err.message);
        } else {
          setErrorMessage('Gagal memuat data keuangan. Silakan coba lagi.');
        }
      } finally {
        setIsLoading(false);
        setIsRefreshing(false);
      }
    },
    [isAuthenticated]
  );

  useEffect(() => {
    if (!isAuthenticated) {
      setSummary(null);
      setAllWallets([]);
      setTransactions([]);
      setBudgets(null);
      setBillsData(null);
      setGoalsData(null);
      setIsLoading(false);
      setIsOfflineFallback(false);
      setErrorMessage(null);
      return;
    }

    void refreshAll();
  }, [isAuthenticated, user?.paydayDay, refreshAll]);

  const createWallet = useCallback(
    async (payload: CreateWalletRequest): Promise<WalletDTO> => {
      const created = await kosFlowApi.createWallet(payload);
      await refreshAll({ silent: true });
      return created;
    },
    [refreshAll]
  );

  const updateWallet = useCallback(
    async (id: string, payload: UpdateWalletRequest): Promise<WalletDTO> => {
      const updated = await kosFlowApi.updateWallet(id, payload);
      await refreshAll({ silent: true });
      return updated;
    },
    [refreshAll]
  );

  const createTransaction = useCallback(
    async (
      payload: CreateTransactionRequest,
      idempotencyKey?: string
    ): Promise<CreateTransactionResponse> => {
      const created = await kosFlowApi.createTransaction(payload, idempotencyKey);
      await refreshAll({ silent: true });
      return created;
    },
    [refreshAll]
  );

  const updateTransaction = useCallback(
    async (
      id: string,
      payload: UpdateTransactionRequest
    ): Promise<UpdateTransactionResponse> => {
      const updated = await kosFlowApi.updateTransaction(id, payload);
      await refreshAll({ silent: true });
      return updated;
    },
    [refreshAll]
  );

  const deleteTransaction = useCallback(
    async (id: string): Promise<DeleteTransactionResponse> => {
      const deleted = await kosFlowApi.deleteTransaction(id);
      await refreshAll({ silent: true });
      return deleted;
    },
    [refreshAll]
  );

  const wallets = useMemo(
    () => allWallets.filter((w) => !w.isArchived),
    [allWallets]
  );
  const archivedWallets = useMemo(
    () => allWallets.filter((w) => w.isArchived),
    [allWallets]
  );
  const categories = useMemo(
    () => budgets?.categories ?? [],
    [budgets]
  );
  const bills = useMemo(
    () => billsData?.bills ?? [],
    [billsData]
  );
  const goals = useMemo(
    () => goalsData?.goals ?? [],
    [goalsData]
  );
  const walletById = useMemo(
    () => new Map(allWallets.map((w) => [w.id, w])),
    [allWallets]
  );
  const categoryById = useMemo(
    () => new Map(categories.map((c) => [c.categoryId, c])),
    [categories]
  );

  const value = useMemo<FinanceContextValue>(
    () => ({
      summary,
      wallets,
      archivedWallets,
      allWallets,
      transactions,
      budgets,
      billsData,
      bills,
      goalsData,
      goals,
      categories,
      walletById,
      categoryById,
      isLoading,
      isRefreshing,
      isOfflineFallback,
      errorMessage,
      refreshAll,
      createWallet,
      updateWallet,
      createTransaction,
      updateTransaction,
      deleteTransaction,
    }),
    [
      summary,
      wallets,
      archivedWallets,
      allWallets,
      transactions,
      budgets,
      billsData,
      bills,
      goalsData,
      goals,
      categories,
      walletById,
      categoryById,
      isLoading,
      isRefreshing,
      isOfflineFallback,
      errorMessage,
      refreshAll,
      createWallet,
      updateWallet,
      createTransaction,
      updateTransaction,
      deleteTransaction,
    ]
  );

  return createElement(FinanceContext.Provider, { value }, children);
}

export function useFinanceStore(): FinanceContextValue {
  const ctx = useContext(FinanceContext);
  if (!ctx) {
    throw new Error('useFinanceStore must be used inside FinanceProvider');
  }
  return ctx;
}
