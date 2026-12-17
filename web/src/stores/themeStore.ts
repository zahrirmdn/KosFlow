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

export type ThemePreference = 'light' | 'dark' | 'system';

const THEME_STORAGE_KEY = 'kosflow_theme_preference';
const HIDE_BALANCE_STORAGE_KEY = 'kosflow_balance_hidden';

interface ThemeContextValue {
  themePreference: ThemePreference;
  resolvedTheme: 'light' | 'dark';
  isBalanceHidden: boolean;
  setThemePreference: (pref: ThemePreference) => void;
  setBalanceHidden: (hidden: boolean) => void;
  toggleBalanceHidden: () => void;
}

const ThemeContext = createContext<ThemeContextValue | null>(null);

function readStoredTheme(): ThemePreference {
  try {
    const raw = window.localStorage.getItem(THEME_STORAGE_KEY);
    if (raw === 'light' || raw === 'dark' || raw === 'system') {
      return raw;
    }
  } catch {
    // Ignore storage read failure
  }
  return 'system';
}

function readStoredBalanceHidden(): boolean {
  try {
    return window.localStorage.getItem(HIDE_BALANCE_STORAGE_KEY) === 'true';
  } catch {
    return false;
  }
}

function getSystemPrefersDark(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return false;
  }
  return window.matchMedia('(prefers-color-scheme: dark)').matches;
}

export function ThemeProvider({ children }: { children: ReactNode }) {
  const [themePreference, setThemePreferenceState] = useState<ThemePreference>(readStoredTheme);
  const [systemPrefersDark, setSystemPrefersDark] = useState<boolean>(getSystemPrefersDark);
  const [isBalanceHidden, setIsBalanceHiddenState] = useState<boolean>(readStoredBalanceHidden);

  useEffect(() => {
    if (typeof window.matchMedia !== 'function') return;
    const media = window.matchMedia('(prefers-color-scheme: dark)');
    const onChange = (event: MediaQueryListEvent) => {
      setSystemPrefersDark(event.matches);
    };
    media.addEventListener('change', onChange);
    return () => media.removeEventListener('change', onChange);
  }, []);

  const resolvedTheme: 'light' | 'dark' =
    themePreference === 'system' ? (systemPrefersDark ? 'dark' : 'light') : themePreference;

  useEffect(() => {
    const root = document.documentElement;
    if (resolvedTheme === 'dark') {
      root.classList.add('dark');
    } else {
      root.classList.remove('dark');
    }
    const themeMeta = document.querySelector('meta[name="theme-color"]');
    if (themeMeta) {
      themeMeta.setAttribute('content', resolvedTheme === 'dark' ? '#0F1115' : '#F4F4F6');
    }
  }, [resolvedTheme]);

  const setThemePreference = useCallback((pref: ThemePreference) => {
    setThemePreferenceState(pref);
    try {
      window.localStorage.setItem(THEME_STORAGE_KEY, pref);
    } catch {
      // Ignore storage write failure
    }
  }, []);

  const setBalanceHidden = useCallback((hidden: boolean) => {
    setIsBalanceHiddenState(hidden);
    try {
      window.localStorage.setItem(HIDE_BALANCE_STORAGE_KEY, String(hidden));
    } catch {
      // Ignore storage write failure
    }
  }, []);

  const toggleBalanceHidden = useCallback(() => {
    setIsBalanceHiddenState((prev) => {
      const next = !prev;
      try {
        window.localStorage.setItem(HIDE_BALANCE_STORAGE_KEY, String(next));
      } catch {
        // Ignore storage write failure
      }
      return next;
    });
  }, []);

  const value = useMemo<ThemeContextValue>(
    () => ({
      themePreference,
      resolvedTheme,
      isBalanceHidden,
      setThemePreference,
      setBalanceHidden,
      toggleBalanceHidden,
    }),
    [
      themePreference,
      resolvedTheme,
      isBalanceHidden,
      setThemePreference,
      setBalanceHidden,
      toggleBalanceHidden,
    ]
  );

  return createElement(ThemeContext.Provider, { value }, children);
}

export function useThemeStore(): ThemeContextValue {
  const ctx = useContext(ThemeContext);
  if (!ctx) {
    throw new Error('useThemeStore must be used inside ThemeProvider');
  }
  return ctx;
}
