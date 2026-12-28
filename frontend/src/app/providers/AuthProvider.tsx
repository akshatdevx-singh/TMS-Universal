import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react';
import { useServices } from '../../hooks/useServices';
import type { AuthSession, Workspace, WorkspaceRole } from '../../services/types';
import { AuthContext } from './contexts';

export function AuthProvider({ children }: { children: ReactNode }) {
  const services = useServices();
  const [session, setSession] = useState<AuthSession | null>(null);
  const [workspace, setWorkspace] = useState<Workspace | null>(null);
  const [isLoading, setIsLoading] = useState(true);

  const loadState = useCallback(async () => {
    setIsLoading(true);
    try {
      const current = await services.auth.getSession();
      setSession(current);
      if (current?.isAuthenticated) {
        const list = await services.workspace.listWorkspaces();
        setWorkspace(list[0] ?? null);
      } else {
        setWorkspace(null);
      }
    } finally {
      setIsLoading(false);
    }
  }, [services]);

  useEffect(() => {
    void loadState();
  }, [loadState]);

  const signInMock = useCallback(
    async (role: WorkspaceRole) => {
      const next = await services.auth.signInMock(role);
      setSession(next);
      const list = await services.workspace.listWorkspaces();
      setWorkspace(list[0] ?? null);
    },
    [services],
  );

  const signOutMock = useCallback(async () => {
    await services.auth.signOutMock();
    setSession(null);
    setWorkspace(null);
  }, [services]);

  const value = useMemo(
    () => ({ session, workspace, isLoading, signInMock, signOutMock }),
    [session, workspace, isLoading, signInMock, signOutMock],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
