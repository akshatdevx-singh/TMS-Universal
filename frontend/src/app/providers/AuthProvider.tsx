import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react';
import { useServices } from '../../hooks/useServices';
import type { AuthSession, Workspace, WorkspaceRole } from '../../services/types';
import { AuthContext } from './contexts';

function toErrorCode(err: unknown): string {
  if (err instanceof Error && err.message.trim().length > 0) {
    return err.message;
  }
  return 'not_authorised';
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const services = useServices();
  const [session, setSession] = useState<AuthSession | null>(null);
  const [workspace, setWorkspace] = useState<Workspace | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [authError, setAuthError] = useState<string | null>(null);

  const loadState = useCallback(async () => {
    setIsLoading(true);
    setAuthError(null);
    try {
      const current = await services.auth.getSession();
      if (!current?.isAuthenticated) {
        setSession(null);
        setWorkspace(null);
        return;
      }
      const list = await services.workspace.listWorkspaces();
      setSession(current);
      setWorkspace(list[0] ?? null);
    } catch (err) {
      setSession(null);
      setWorkspace(null);
      setAuthError(toErrorCode(err));
    } finally {
      setIsLoading(false);
    }
  }, [services]);

  useEffect(() => {
    void loadState();
  }, [loadState]);

  const signInMock = useCallback(
    async (role: WorkspaceRole) => {
      setIsLoading(true);
      setAuthError(null);
      try {
        if (!services.auth.signInMock) {
          throw new Error('not_authorised');
        }
        const next = await services.auth.signInMock(role);
        const list = await services.workspace.listWorkspaces();
        setSession(next);
        setWorkspace(list[0] ?? null);
      } catch (err) {
        setSession(null);
        setWorkspace(null);
        setAuthError(toErrorCode(err));
      } finally {
        setIsLoading(false);
      }
    },
    [services],
  );

  const signOutMock = useCallback(async () => {
    setIsLoading(true);
    setAuthError(null);
    try {
      await services.auth.signOut();
      setSession(null);
      setWorkspace(null);
    } catch (err) {
      setAuthError(toErrorCode(err));
    } finally {
      setIsLoading(false);
    }
  }, [services]);

  const value = useMemo(
    () => ({
      session,
      workspace,
      isLoading,
      authError,
      retryAuth: loadState,
      signInMock,
      signOutMock,
    }),
    [session, workspace, isLoading, authError, loadState, signInMock, signOutMock],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
