import { createContext } from 'react';
import type { ServiceRegistry } from '../../services/repositories';
import type { AppLanguage, AuthSession, Workspace, WorkspaceRole } from '../../services/types';

export interface I18nContextValue {
  language: AppLanguage;
  setLanguage: (lang: AppLanguage) => void;
  toggleLanguage: () => void;
  t: (key: string) => string;
}

export interface AuthContextValue {
  session: AuthSession | null;
  workspace: Workspace | null;
  isLoading: boolean;
  authError: string | null;
  retryAuth: () => Promise<void>;
  signInMock: (role: WorkspaceRole) => Promise<void>;
  signOutMock: () => Promise<void>;
}

export const I18nContext = createContext<I18nContextValue | null>(null);
export const ServiceContext = createContext<ServiceRegistry | null>(null);
export const AuthContext = createContext<AuthContextValue | null>(null);
