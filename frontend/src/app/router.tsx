import { Navigate, Outlet, useRoutes, type RouteObject } from 'react-router-dom';
import { LoadingState } from '../components/feedback/LoadingState';
import { AppShell } from '../components/layout/AppShell';
import { useAuth } from '../hooks/useAuth';
import { LoginScreen } from '../screens/auth/LoginScreen';
import { WorkspaceScreen } from '../screens/auth/WorkspaceScreen';
import { HomeScreen } from '../screens/home/HomeScreen';
import { MoneyScreen } from '../screens/money/MoneyScreen';
import { PortalPlaceholderScreen } from '../screens/portal/PortalPlaceholderScreen';
import { PropertiesScreen } from '../screens/properties/PropertiesScreen';
import { SettingsScreen } from '../screens/settings/SettingsScreen';
import { TenantsScreen } from '../screens/tenants/TenantsScreen';

function RequireAuthLayout() {
  const { session, isLoading } = useAuth();

  if (isLoading) {
    return (
      <div className="mx-auto max-w-[480px] p-4">
        <LoadingState rows={2} />
      </div>
    );
  }

  if (!session?.isAuthenticated) {
    return <Navigate to="/login" replace />;
  }

  return (
    <AppShell>
      <Outlet />
    </AppShell>
  );
}

function RequireAuthNoNav() {
  const { session, isLoading } = useAuth();

  if (isLoading) {
    return (
      <div className="mx-auto max-w-[480px] p-4">
        <LoadingState rows={1} />
      </div>
    );
  }

  if (!session?.isAuthenticated) {
    return <Navigate to="/login" replace />;
  }

  return <Outlet />;
}

const ROUTES: RouteObject[] = [
  { path: '/', element: <Navigate to="/home" replace /> },
  { path: '/login', element: <LoginScreen /> },
  { path: '/portal/:token', element: <PortalPlaceholderScreen /> },
  {
    element: <RequireAuthNoNav />,
    children: [{ path: '/workspace', element: <WorkspaceScreen /> }],
  },
  {
    element: <RequireAuthLayout />,
    children: [
      { path: '/home', element: <HomeScreen /> },
      { path: '/properties', element: <PropertiesScreen /> },
      { path: '/tenants', element: <TenantsScreen /> },
      { path: '/money', element: <MoneyScreen /> },
      { path: '/settings', element: <SettingsScreen /> },
    ],
  },
  { path: '*', element: <Navigate to="/home" replace /> },
];

export function AppRoutes() {
  return useRoutes(ROUTES);
}
