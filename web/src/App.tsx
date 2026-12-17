import { useEffect } from 'react';
import { Navigate, Route, Routes, useSearchParams } from 'react-router-dom';
import { AuthPage } from './features/auth/AuthPage';
import { MainLayout } from './features/tabs/MainLayout';
import { useAuthStore } from './stores/authStore';

function JoinRedirectPage() {
  const [searchParams] = useSearchParams();
  const { setPendingInviteCode } = useAuthStore();

  useEffect(() => {
    const code = searchParams.get('code');
    if (code) {
      setPendingInviteCode(code);
    }
  }, [searchParams, setPendingInviteCode]);

  return <Navigate to="/" replace />;
}

function RootRoute() {
  const { isAuthenticated } = useAuthStore();
  return isAuthenticated ? <MainLayout /> : <AuthPage />;
}

export function App() {
  return (
    <Routes>
      <Route path="/" element={<RootRoute />} />
      <Route path="/join" element={<JoinRedirectPage />} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}

export default App;
