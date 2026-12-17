import {
  createContext,
  createElement,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react';
import { ApiClientError, configureApiAuthBindings, kosFlowApi } from '../lib/api';
import { clearAllCache, getCachedJson, setCachedJson } from '../lib/cache';
import { clearPinCode } from '../lib/pinLock';
import type {
  AuthResponse,
  ChangePasswordRequest,
  DeleteAccountResponse,
  UpdateMeRequest,
  UserPublic,
} from '../lib/types';

const ACCESS_TOKEN_KEY = 'kosflow_access_token';
const REFRESH_TOKEN_KEY = 'kosflow_refresh_token';
const PENDING_INVITE_KEY = 'kosflow_pending_invite_code';
const USER_CACHE_KEY = 'auth_user_profile';

interface AuthContextValue {
  accessToken: string | null;
  user: UserPublic | null;
  isAuthenticated: boolean;
  isRefreshingProfile: boolean;
  isOfflineFallback: boolean;
  profileError: string | null;
  pendingInviteCode: string | null;
  login: (email: string, password: string) => Promise<UserPublic>;
  register: (name: string, email: string, password: string) => Promise<UserPublic>;
  refreshMe: () => Promise<UserPublic | null>;
  updateProfile: (payload: UpdateMeRequest) => Promise<UserPublic>;
  changePassword: (payload: ChangePasswordRequest) => Promise<string>;
  deleteAccount: () => Promise<DeleteAccountResponse>;
  logout: () => void;
  setPendingInviteCode: (code: string | null) => void;
  clearPendingInviteCode: () => void;
}

const AuthContext = createContext<AuthContextValue | null>(null);

function readStorage(key: string): string | null {
  try {
    const val = window.localStorage.getItem(key);
    return val && val.trim().length > 0 ? val : null;
  } catch {
    return null;
  }
}

function writeStorage(key: string, value: string | null): void {
  try {
    if (value && value.trim().length > 0) {
      window.localStorage.setItem(key, value);
    } else {
      window.localStorage.removeItem(key);
    }
  } catch {
    // Ignore storage error
  }
}

export function normalizeInviteCode(raw: string | null | undefined): string | null {
  if (!raw) return null;
  const cleaned = raw.trim().toUpperCase().replace(/[^A-Z0-9]/g, '');
  return cleaned.length > 0 ? cleaned.slice(0, 12) : null;
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const [accessToken, setAccessToken] = useState<string | null>(() => readStorage(ACCESS_TOKEN_KEY));
  const [refreshToken, setRefreshToken] = useState<string | null>(() =>
    readStorage(REFRESH_TOKEN_KEY)
  );
  const [user, setUser] = useState<UserPublic | null>(() =>
    getCachedJson<UserPublic>(USER_CACHE_KEY)
  );
  const [isRefreshingProfile, setIsRefreshingProfile] = useState(false);
  const [isOfflineFallback, setIsOfflineFallback] = useState(false);
  const [profileError, setProfileError] = useState<string | null>(null);
  const [pendingInviteCode, setPendingInviteCodeState] = useState<string | null>(() =>
    normalizeInviteCode(readStorage(PENDING_INVITE_KEY))
  );

  const logout = useCallback(() => {
    writeStorage(ACCESS_TOKEN_KEY, null);
    writeStorage(REFRESH_TOKEN_KEY, null);
    clearAllCache();
    setAccessToken(null);
    setRefreshToken(null);
    setUser(null);
    setProfileError(null);
    setIsOfflineFallback(false);
  }, []);

  useEffect(() => {
    configureApiAuthBindings({
      getAccessToken: () => accessToken,
      getRefreshToken: () => refreshToken,
      onTokensRefreshed: (nextAccess, nextRefresh) => {
        writeStorage(ACCESS_TOKEN_KEY, nextAccess);
        setAccessToken(nextAccess);
        if (nextRefresh !== undefined) {
          writeStorage(REFRESH_TOKEN_KEY, nextRefresh);
          setRefreshToken(nextRefresh);
        }
      },
      onUnauthorized: () => {
        logout();
      },
    });
  }, [accessToken, refreshToken, logout]);

  const applyAuthResponse = useCallback((response: AuthResponse): UserPublic => {
    writeStorage(ACCESS_TOKEN_KEY, response.accessToken);
    if (response.refreshToken) {
      writeStorage(REFRESH_TOKEN_KEY, response.refreshToken);
      setRefreshToken(response.refreshToken);
    }
    setCachedJson(USER_CACHE_KEY, response.user);
    setAccessToken(response.accessToken);
    setUser(response.user);
    setProfileError(null);
    setIsOfflineFallback(false);
    return response.user;
  }, []);

  const refreshMe = useCallback(async (): Promise<UserPublic | null> => {
    if (!accessToken) return null;
    setIsRefreshingProfile(true);
    setProfileError(null);
    try {
      const me = await kosFlowApi.getMe();
      setCachedJson(USER_CACHE_KEY, me);
      setUser(me);
      setIsOfflineFallback(false);
      return me;
    } catch (err) {
      if (err instanceof ApiClientError && err.isLikelyOffline) {
        const cached = getCachedJson<UserPublic>(USER_CACHE_KEY);
        if (cached) {
          setUser(cached);
          setIsOfflineFallback(true);
          return cached;
        }
      }
      if (err instanceof ApiClientError) {
        setProfileError(err.message);
      } else {
        setProfileError('Gagal memuat profil akun.');
      }
      return null;
    } finally {
      setIsRefreshingProfile(false);
    }
  }, [accessToken]);

  useEffect(() => {
    if (accessToken) {
      void refreshMe();
    }
  }, [accessToken, refreshMe]);

  const login = useCallback(
    async (email: string, password: string): Promise<UserPublic> => {
      const response = await kosFlowApi.login({ email: email.trim(), password });
      return applyAuthResponse(response);
    },
    [applyAuthResponse]
  );

  const register = useCallback(
    async (name: string, email: string, password: string): Promise<UserPublic> => {
      const response = await kosFlowApi.register({
        name: name.trim(),
        email: email.trim(),
        password,
      });
      return applyAuthResponse(response);
    },
    [applyAuthResponse]
  );

  const updateProfile = useCallback(
    async (payload: UpdateMeRequest): Promise<UserPublic> => {
      const updated = await kosFlowApi.updateMe(payload);
      setCachedJson(USER_CACHE_KEY, updated);
      setUser(updated);
      return updated;
    },
    []
  );

  const changePassword = useCallback(
    async (payload: ChangePasswordRequest): Promise<string> => {
      const res = await kosFlowApi.changePassword(payload);
      return res.message;
    },
    []
  );

  const deleteAccount = useCallback(async (): Promise<DeleteAccountResponse> => {
    const res = await kosFlowApi.deleteAccount();
    clearPinCode();
    logout();
    return res;
  }, [logout]);

  const setPendingInviteCode = useCallback((code: string | null) => {
    const normalized = normalizeInviteCode(code);
    writeStorage(PENDING_INVITE_KEY, normalized);
    setPendingInviteCodeState(normalized);
  }, []);

  const clearPendingInviteCode = useCallback(() => {
    writeStorage(PENDING_INVITE_KEY, null);
    setPendingInviteCodeState(null);
  }, []);

  const value = useMemo<AuthContextValue>(
    () => ({
      accessToken,
      user,
      isAuthenticated: Boolean(accessToken),
      isRefreshingProfile,
      isOfflineFallback,
      profileError,
      pendingInviteCode,
      login,
      register,
      refreshMe,
      updateProfile,
      changePassword,
      deleteAccount,
      logout,
      setPendingInviteCode,
      clearPendingInviteCode,
    }),
    [
      accessToken,
      user,
      isRefreshingProfile,
      isOfflineFallback,
      profileError,
      pendingInviteCode,
      login,
      register,
      refreshMe,
      updateProfile,
      changePassword,
      deleteAccount,
      logout,
      setPendingInviteCode,
      clearPendingInviteCode,
    ]
  );

  return createElement(AuthContext.Provider, { value }, children);
}

export function useAuthStore(): AuthContextValue {
  const ctx = useContext(AuthContext);
  if (!ctx) {
    throw new Error('useAuthStore must be used inside AuthProvider');
  }
  return ctx;
}
