import type {
  ApiErrorPayload,
  AuthResponse,
  BillsListResponse,
  BudgetsSummaryResponse,
  ChangePasswordRequest,
  ChangePasswordResponse,
  ConfirmSettlementResponse,
  ContributeGoalRequest,
  ContributeGoalResponse,
  CreateBillRequest,
  CreateGoalRequest,
  CreateSettlementRequest,
  CreateTransactionRequest,
  CreateTransactionResponse,
  CreateWalletRequest,
  DashboardSummaryResponse,
  DeleteAccountResponse,
  DeleteGroupResponse,
  DeleteTransactionResponse,
  FinancialGoalDTO,
  GoalStepDTO,
  GoalsListResponse,
  GroupBalancesResponse,
  GroupDTO,
  GroupMemberDTO,
  GroupMembersManagementResponse,
  GroupMembershipResponse,
  GroupSettlementItemDTO,
  HealthResponse,
  MonthlyAnalyticsResponse,
  ParseReceiptRequest,
  ParseReceiptResponse,
  PayBillRequest,
  PayBillResponse,
  RecurringBillDTO,
  RemoveGroupMemberResponse,
  SettlementDTO,
  TransactionDTO,
  TransactionDetailResponse,
  TransactionType,
  UpdateBillRequest,
  UpdateGoalRequest,
  UpdateMeRequest,
  UpdateTransactionRequest,
  UpdateTransactionResponse,
  UpdateWalletRequest,
  UpsertBudgetItem,
  UserPublic,
  WalletDTO,
} from './types';

export const DEFAULT_API_BASE_URL = 'https://kosflow-backend-iota.vercel.app/api/v1';

const REQUEST_TIMEOUT_MS = 15_000;
const GET_MAX_ATTEMPTS = 3;
const RETRYABLE_STATUSES = new Set([502, 503, 504]);

function normalizeApiBaseUrl(raw: string): string {
  const trimmed = raw.trim().replace(/\/+$/, '');
  if (!trimmed) return DEFAULT_API_BASE_URL;
  return trimmed.endsWith('/api/v1') ? trimmed : `${trimmed}/api/v1`;
}

export const API_BASE_URL = normalizeApiBaseUrl(
  import.meta.env.VITE_API_BASE_URL || DEFAULT_API_BASE_URL
);

export class ApiClientError extends Error {
  readonly statusCode: number;
  readonly code: string;
  readonly details?: unknown;
  readonly isNetworkError: boolean;

  constructor(options: {
    statusCode: number;
    code: string;
    message: string;
    details?: unknown;
    isNetworkError?: boolean;
  }) {
    super(options.message);
    this.name = 'ApiClientError';
    this.statusCode = options.statusCode;
    this.code = options.code;
    this.details = options.details;
    this.isNetworkError = Boolean(options.isNetworkError);
  }

  get isLikelyOffline(): boolean {
    return this.isNetworkError || RETRYABLE_STATUSES.has(this.statusCode);
  }
}

type TokenBindings = {
  getAccessToken: () => string | null;
  getRefreshToken: () => string | null;
  onTokensRefreshed: (accessToken: string, refreshToken?: string | null) => void;
  onUnauthorized: () => void;
};

let tokenBindings: TokenBindings = {
  getAccessToken: () => window.localStorage.getItem('kosflow_access_token'),
  getRefreshToken: () => window.localStorage.getItem('kosflow_refresh_token'),
  onTokensRefreshed: (accessToken, refreshToken) => {
    window.localStorage.setItem('kosflow_access_token', accessToken);
    if (refreshToken) {
      window.localStorage.setItem('kosflow_refresh_token', refreshToken);
    }
  },
  onUnauthorized: () => {
    window.localStorage.removeItem('kosflow_access_token');
    window.localStorage.removeItem('kosflow_refresh_token');
  },
};

export function configureApiAuthBindings(bindings: TokenBindings): void {
  tokenBindings = bindings;
}

let inFlightRefresh: Promise<string | null> | null = null;

async function attemptTokenRefresh(): Promise<string | null> {
  const refreshToken = tokenBindings.getRefreshToken();
  if (!refreshToken) return null;

  if (inFlightRefresh) {
    return inFlightRefresh;
  }

  inFlightRefresh = (async () => {
    try {
      const controller = new AbortController();
      const timer = window.setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
      const response = await fetch(`${API_BASE_URL}/auth/refresh`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        body: JSON.stringify({ refreshToken }),
        signal: controller.signal,
      }).finally(() => window.clearTimeout(timer));

      if (!response.ok) {
        return null;
      }

      const data = (await response.json()) as Partial<AuthResponse>;
      if (!data.accessToken) {
        return null;
      }
      tokenBindings.onTokensRefreshed(data.accessToken, data.refreshToken);
      return data.accessToken;
    } catch {
      return null;
    } finally {
      inFlightRefresh = null;
    }
  })();

  return inFlightRefresh;
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => window.setTimeout(resolve, ms));
}

export function createIdempotencyKey(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID();
  }
  return `kf-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
}

interface RequestOptions {
  method?: 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';
  body?: unknown;
  requiresAuth?: boolean;
  idempotencyKey?: string;
  baseOverride?: string;
  timeoutMs?: number;
}

async function parseErrorResponse(response: Response): Promise<ApiClientError> {
  const contentType = response.headers.get('content-type') ?? '';
  if (contentType.includes('application/json')) {
    try {
      const payload = (await response.json()) as Partial<ApiErrorPayload>;
      return new ApiClientError({
        statusCode: response.status,
        code: payload.error || 'ServerError',
        message:
          payload.message ||
          (response.status === 401
            ? 'Sesi login tidak valid atau sudah berakhir.'
            : `Terjadi kesalahan server (${response.status}).`),
        details: payload.details,
      });
    } catch {
      // Fallback below
    }
  }

  return new ApiClientError({
    statusCode: response.status,
    code: 'ServerError',
    message:
      response.status === 401
        ? 'Sesi login tidak valid atau sudah berakhir.'
        : `Server mengembalikan status ${response.status}.`,
  });
}

async function executeFetch(
  url: string,
  options: RequestOptions,
  idempotencyKey?: string,
  tokenOverride?: string
): Promise<Response> {
  const method = options.method ?? 'GET';
  const headers: Record<string, string> = {
    Accept: 'application/json',
  };

  if (options.body !== undefined) {
    headers['Content-Type'] = 'application/json';
  }

  if (options.requiresAuth !== false) {
    const token = tokenOverride ?? tokenBindings.getAccessToken();
    if (token) {
      headers.Authorization = `Bearer ${token}`;
    }
  }

  if ((method === 'POST' || method === 'PUT' || method === 'PATCH') && idempotencyKey) {
    headers['Idempotency-Key'] = idempotencyKey;
  }

  const controller = new AbortController();
  const timeoutMs = options.timeoutMs ?? REQUEST_TIMEOUT_MS;
  const timeoutId = window.setTimeout(() => controller.abort(), timeoutMs);

  try {
    return await fetch(url, {
      method,
      headers,
      body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
      signal: controller.signal,
    });
  } catch (err) {
    const isTimeout = err instanceof DOMException && err.name === 'AbortError';
    throw new ApiClientError({
      statusCode: 0,
      code: isTimeout ? 'RequestTimeout' : 'NetworkError',
      message: isTimeout
        ? 'Permintaan ke server melebihi batas waktu. Coba lagi sebentar.'
        : 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
      isNetworkError: true,
    });
  } finally {
    window.clearTimeout(timeoutId);
  }
}

export async function apiRequest<T>(
  path: string,
  options: RequestOptions = {}
): Promise<T> {
  const method = options.method ?? 'GET';
  const base = options.baseOverride ?? API_BASE_URL;
  const normalizedPath = path.startsWith('/') ? path : `/${path}`;
  const url = `${base}${normalizedPath}`;
  const maxAttempts = method === 'GET' ? GET_MAX_ATTEMPTS : 1;
  const idempotencyKey =
    method === 'POST' || method === 'PUT' || method === 'PATCH'
      ? options.idempotencyKey ?? createIdempotencyKey()
      : undefined;

  let lastError: ApiClientError | null = null;

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      let response = await executeFetch(url, options, idempotencyKey);

      if (response.status === 401 && options.requiresAuth !== false) {
        const refreshedToken = await attemptTokenRefresh();
        if (refreshedToken) {
          response = await executeFetch(url, options, idempotencyKey, refreshedToken);
        }
        if (response.status === 401) {
          tokenBindings.onUnauthorized();
          throw await parseErrorResponse(response);
        }
      }

      if (RETRYABLE_STATUSES.has(response.status) && attempt < maxAttempts) {
        await sleep(attempt === 1 ? 450 : 1100);
        continue;
      }

      if (!response.ok) {
        throw await parseErrorResponse(response);
      }

      if (response.status === 204) {
        return undefined as T;
      }

      return (await response.json()) as T;
    } catch (error) {
      const apiError =
        error instanceof ApiClientError
          ? error
          : new ApiClientError({
              statusCode: 0,
              code: 'NetworkError',
              message: 'Koneksi jaringan gagal.',
              isNetworkError: true,
            });
      lastError = apiError;

      if (attempt < maxAttempts && apiError.isLikelyOffline) {
        await sleep(attempt === 1 ? 450 : 1100);
        continue;
      }
      throw apiError;
    }
  }

  throw (
    lastError ??
    new ApiClientError({
      statusCode: 0,
      code: 'NetworkError',
      message: 'Permintaan gagal dijalankan.',
      isNetworkError: true,
    })
  );
}

export const kosFlowApi = {
  login(payload: { email: string; password: string }): Promise<AuthResponse> {
    return apiRequest<AuthResponse>('/auth/login', {
      method: 'POST',
      body: payload,
      requiresAuth: false,
    });
  },

  register(payload: { name: string; email: string; password: string }): Promise<AuthResponse> {
    return apiRequest<AuthResponse>('/auth/register', {
      method: 'POST',
      body: payload,
      requiresAuth: false,
    });
  },

  getMe(): Promise<UserPublic> {
    return apiRequest<UserPublic>('/auth/me', {
      method: 'GET',
      requiresAuth: true,
    });
  },

  health(): Promise<HealthResponse> {
    const rootOrigin = API_BASE_URL.replace(/\/api\/v1$/, '');
    return apiRequest<HealthResponse>('/health', {
      method: 'GET',
      requiresAuth: false,
      baseOverride: rootOrigin,
    });
  },

  getDashboardSummary(month?: string): Promise<DashboardSummaryResponse> {
    const query = month ? `?month=${encodeURIComponent(month)}` : '';
    return apiRequest<DashboardSummaryResponse>(`/dashboard/summary${query}`, {
      method: 'GET',
    });
  },

  async getWallets(includeArchived = false): Promise<WalletDTO[]> {
    const query = includeArchived ? '?includeArchived=true' : '';
    const data = await apiRequest<{ wallets: WalletDTO[] }>(`/wallets${query}`, {
      method: 'GET',
    });
    return data.wallets;
  },

  async createWallet(payload: CreateWalletRequest): Promise<WalletDTO> {
    const data = await apiRequest<{ wallet: WalletDTO }>('/wallets', {
      method: 'POST',
      body: payload,
    });
    return data.wallet;
  },

  async updateWallet(id: string, payload: UpdateWalletRequest): Promise<WalletDTO> {
    const data = await apiRequest<{ wallet: WalletDTO }>(`/wallets/${encodeURIComponent(id)}`, {
      method: 'PATCH',
      body: payload,
    });
    return data.wallet;
  },

  async getTransactions(params?: {
    type?: TransactionType;
    walletId?: string;
    groupId?: string;
    limit?: number;
    offset?: number;
  }): Promise<TransactionDTO[]> {
    const search = new URLSearchParams();
    if (params?.type) search.set('type', params.type);
    if (params?.walletId) search.set('walletId', params.walletId);
    if (params?.groupId) search.set('groupId', params.groupId);
    if (params?.limit !== undefined) search.set('limit', String(params.limit));
    if (params?.offset !== undefined) search.set('offset', String(params.offset));
    const qs = search.toString();
    const data = await apiRequest<{ transactions: TransactionDTO[] }>(
      `/transactions${qs ? `?${qs}` : ''}`,
      { method: 'GET' }
    );
    return data.transactions;
  },

  getTransactionDetail(id: string): Promise<TransactionDetailResponse> {
    return apiRequest<TransactionDetailResponse>(`/transactions/${encodeURIComponent(id)}`, {
      method: 'GET',
    });
  },

  createTransaction(
    payload: CreateTransactionRequest,
    idempotencyKey?: string
  ): Promise<CreateTransactionResponse> {
    const resolvedKey = idempotencyKey ?? payload.idempotencyKey ?? createIdempotencyKey();
    return apiRequest<CreateTransactionResponse>('/transactions', {
      method: 'POST',
      body: {
        ...payload,
        source: payload.source ?? 'app',
        idempotencyKey: resolvedKey,
      },
      idempotencyKey: resolvedKey,
    });
  },

  deleteTransaction(id: string): Promise<DeleteTransactionResponse> {
    return apiRequest<DeleteTransactionResponse>(`/transactions/${encodeURIComponent(id)}`, {
      method: 'DELETE',
    });
  },

  getBudgets(month?: string): Promise<BudgetsSummaryResponse> {
    const query = month ? `?month=${encodeURIComponent(month)}` : '';
    return apiRequest<BudgetsSummaryResponse>(`/budgets${query}`, {
      method: 'GET',
    });
  },

  parseReceipt(payload: ParseReceiptRequest): Promise<ParseReceiptResponse> {
    return apiRequest<ParseReceiptResponse>('/ocr/parse-receipt', {
      method: 'POST',
      body: payload,
      timeoutMs: 18_000,
    });
  },

  updateTransaction(
    id: string,
    payload: UpdateTransactionRequest
  ): Promise<UpdateTransactionResponse> {
    return apiRequest<UpdateTransactionResponse>(`/transactions/${encodeURIComponent(id)}`, {
      method: 'PATCH',
      body: payload,
    });
  },

  async getGroups(): Promise<GroupDTO[]> {
    const data = await apiRequest<{ groups: GroupDTO[] }>('/groups', { method: 'GET' });
    return data.groups;
  },

  async getGroup(id: string): Promise<GroupDTO> {
    const data = await apiRequest<{ group: GroupDTO }>(`/groups/${encodeURIComponent(id)}`, {
      method: 'GET',
    });
    return data.group;
  },

  createGroup(payload: {
    name: string;
    description?: string;
    displayName?: string;
  }): Promise<GroupMembershipResponse> {
    return apiRequest<GroupMembershipResponse>('/groups', {
      method: 'POST',
      body: payload,
    });
  },

  joinGroup(payload: {
    inviteCode: string;
    displayName?: string;
  }): Promise<GroupMembershipResponse> {
    return apiRequest<GroupMembershipResponse>('/groups/join', {
      method: 'POST',
      body: {
        inviteCode: payload.inviteCode.trim().toUpperCase(),
        displayName: payload.displayName,
      },
    });
  },

  getGroupBalances(groupId: string): Promise<GroupBalancesResponse> {
    return apiRequest<GroupBalancesResponse>(`/groups/${encodeURIComponent(groupId)}/balances`, {
      method: 'GET',
    });
  },

  getGroupMembersManagement(groupId: string): Promise<GroupMembersManagementResponse> {
    return apiRequest<GroupMembersManagementResponse>(
      `/groups/${encodeURIComponent(groupId)}/members`,
      { method: 'GET' }
    );
  },

  removeGroupMember(groupId: string, memberId: string): Promise<RemoveGroupMemberResponse> {
    return apiRequest<RemoveGroupMemberResponse>(
      `/groups/${encodeURIComponent(groupId)}/members/${encodeURIComponent(memberId)}`,
      { method: 'DELETE' }
    );
  },

  async addGuestMember(groupId: string, displayName: string): Promise<GroupMemberDTO> {
    const data = await apiRequest<{ membership: GroupMemberDTO }>(
      `/groups/${encodeURIComponent(groupId)}/guests`,
      {
        method: 'POST',
        body: { displayName: displayName.trim() },
      }
    );
    return data.membership;
  },

  async leaveGroup(groupId: string): Promise<GroupMemberDTO> {
    const data = await apiRequest<{ membership: GroupMemberDTO }>(
      `/groups/${encodeURIComponent(groupId)}/leave`,
      { method: 'POST' }
    );
    return data.membership;
  },

  deleteGroup(groupId: string): Promise<DeleteGroupResponse> {
    return apiRequest<DeleteGroupResponse>(`/groups/${encodeURIComponent(groupId)}`, {
      method: 'DELETE',
    });
  },

  async getGroupSettlements(groupId: string): Promise<GroupSettlementItemDTO[]> {
    const data = await apiRequest<{ settlements: GroupSettlementItemDTO[] }>(
      `/groups/${encodeURIComponent(groupId)}/settlements`,
      { method: 'GET' }
    );
    return data.settlements;
  },

  async createGroupSettlement(
    groupId: string,
    payload: CreateSettlementRequest
  ): Promise<SettlementDTO> {
    const data = await apiRequest<{ settlement: SettlementDTO }>(
      `/groups/${encodeURIComponent(groupId)}/settlements`,
      {
        method: 'POST',
        body: payload,
      }
    );
    return data.settlement;
  },

  confirmSettlement(
    settlementId: string,
    toWalletId?: string
  ): Promise<ConfirmSettlementResponse> {
    return apiRequest<ConfirmSettlementResponse>(
      `/settlements/${encodeURIComponent(settlementId)}/confirm`,
      {
        method: 'PATCH',
        body: toWalletId ? { toWalletId } : {},
      }
    );
  },

  async rejectSettlement(settlementId: string, reason: string): Promise<SettlementDTO> {
    const data = await apiRequest<{ settlement: SettlementDTO }>(
      `/settlements/${encodeURIComponent(settlementId)}/reject`,
      {
        method: 'PATCH',
        body: { reason: reason.trim() },
      }
    );
    return data.settlement;
  },

  updateBudgets(month: string, items: UpsertBudgetItem[]): Promise<BudgetsSummaryResponse> {
    return apiRequest<BudgetsSummaryResponse>('/budgets', {
      method: 'PUT',
      body: { month, items },
    });
  },

  getMonthlyAnalytics(month?: string): Promise<MonthlyAnalyticsResponse> {
    const query = month ? `?month=${encodeURIComponent(month)}` : '';
    return apiRequest<MonthlyAnalyticsResponse>(`/analytics/monthly${query}`, {
      method: 'GET',
    });
  },

  getBills(month?: string): Promise<BillsListResponse> {
    const query = month ? `?month=${encodeURIComponent(month)}` : '';
    return apiRequest<BillsListResponse>(`/bills${query}`, { method: 'GET' });
  },

  async createBill(payload: CreateBillRequest): Promise<RecurringBillDTO> {
    const data = await apiRequest<{ bill: RecurringBillDTO }>('/bills', {
      method: 'POST',
      body: payload,
    });
    return data.bill;
  },

  async updateBill(id: string, payload: UpdateBillRequest): Promise<RecurringBillDTO> {
    const data = await apiRequest<{ bill: RecurringBillDTO }>(
      `/bills/${encodeURIComponent(id)}`,
      {
        method: 'PATCH',
        body: payload,
      }
    );
    return data.bill;
  },

  deleteBill(id: string): Promise<{ deleted: boolean; id: string }> {
    return apiRequest<{ deleted: boolean; id: string }>(
      `/bills/${encodeURIComponent(id)}`,
      { method: 'DELETE' }
    );
  },

  payBill(id: string, payload: PayBillRequest = {}): Promise<PayBillResponse> {
    return apiRequest<PayBillResponse>(`/bills/${encodeURIComponent(id)}/pay`, {
      method: 'POST',
      body: payload,
    });
  },

  getGoals(month?: string): Promise<GoalsListResponse> {
    const query = month ? `?month=${encodeURIComponent(month)}` : '';
    return apiRequest<GoalsListResponse>(`/goals${query}`, { method: 'GET' });
  },

  async createGoal(payload: CreateGoalRequest): Promise<FinancialGoalDTO> {
    const data = await apiRequest<{ goal: FinancialGoalDTO }>('/goals', {
      method: 'POST',
      body: payload,
    });
    return data.goal;
  },

  async updateGoal(id: string, payload: UpdateGoalRequest): Promise<FinancialGoalDTO> {
    const data = await apiRequest<{ goal: FinancialGoalDTO }>(
      `/goals/${encodeURIComponent(id)}`,
      {
        method: 'PATCH',
        body: payload,
      }
    );
    return data.goal;
  },

  deleteGoal(id: string): Promise<{ deleted: boolean; id: string }> {
    return apiRequest<{ deleted: boolean; id: string }>(
      `/goals/${encodeURIComponent(id)}`,
      { method: 'DELETE' }
    );
  },

  async createGoalStep(
    goalId: string,
    payload: { title: string; sortOrder?: number }
  ): Promise<GoalStepDTO> {
    const data = await apiRequest<{ step: GoalStepDTO }>(
      `/goals/${encodeURIComponent(goalId)}/steps`,
      {
        method: 'POST',
        body: payload,
      }
    );
    return data.step;
  },

  async updateGoalStep(
    goalId: string,
    stepId: string,
    payload: { title?: string; isCompleted?: boolean; sortOrder?: number }
  ): Promise<GoalStepDTO> {
    const data = await apiRequest<{ step: GoalStepDTO }>(
      `/goals/${encodeURIComponent(goalId)}/steps/${encodeURIComponent(stepId)}`,
      {
        method: 'PATCH',
        body: payload,
      }
    );
    return data.step;
  },

  deleteGoalStep(goalId: string, stepId: string): Promise<{ deleted: boolean; id: string }> {
    return apiRequest<{ deleted: boolean; id: string }>(
      `/goals/${encodeURIComponent(goalId)}/steps/${encodeURIComponent(stepId)}`,
      { method: 'DELETE' }
    );
  },

  contributeToGoal(
    goalId: string,
    payload: ContributeGoalRequest,
    idempotencyKey?: string
  ): Promise<ContributeGoalResponse> {
    const resolvedKey = idempotencyKey ?? payload.idempotencyKey ?? createIdempotencyKey();
    return apiRequest<ContributeGoalResponse>(
      `/goals/${encodeURIComponent(goalId)}/contribute`,
      {
        method: 'POST',
        body: {
          ...payload,
          idempotencyKey: resolvedKey,
        },
        idempotencyKey: resolvedKey,
      }
    );
  },

  updateMe(payload: UpdateMeRequest): Promise<UserPublic> {
    return apiRequest<UserPublic>('/auth/me', {
      method: 'PATCH',
      body: payload,
    });
  },

  changePassword(payload: ChangePasswordRequest): Promise<ChangePasswordResponse> {
    return apiRequest<ChangePasswordResponse>('/auth/change-password', {
      method: 'POST',
      body: payload,
    });
  },

  deleteAccount(): Promise<DeleteAccountResponse> {
    return apiRequest<DeleteAccountResponse>('/auth/account', {
      method: 'DELETE',
    });
  },
};
