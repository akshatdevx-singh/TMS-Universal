import type {
  AuthRepo,
  BillingRepo,
  MeterRepo,
  MoneyRepo,
  PortalRepo,
  PropertyRepo,
  ServiceRegistry,
  TenantRepo,
  WorkspaceRepo,
} from '../repositories';
import type { AuthSession, WorkspaceRole } from '../types';
import {
  MOCK_ACCOUNTS,
  MOCK_BILL_STATUSES,
  MOCK_CO_OWNER_USER,
  MOCK_METER_READINGS,
  MOCK_METERS,
  MOCK_OWNER_USER,
  MOCK_PAYMENTS,
  MOCK_PROPERTIES,
  MOCK_TENANTS,
  MOCK_UNITS,
  MOCK_WORKSPACES,
} from './seed';

export interface MockServiceOptions {
  initialRole?: WorkspaceRole | null;
  simulateError?: boolean;
  simulateAuthError?: boolean;
  simulateWorkspaceError?: boolean;
}

export function createMockServices(options: MockServiceOptions = {}): ServiceRegistry {
  // Default launch state is unauthenticated so the user starts at /login.
  let activeRole: WorkspaceRole | null = options.initialRole ?? null;
  const simulateError = options.simulateError ?? false;
  const simulateAuthError = options.simulateAuthError ?? false;
  const simulateWorkspaceError = options.simulateWorkspaceError ?? false;

  const maybeThrow = () => {
    if (simulateError) {
      throw new Error('not_authorised');
    }
  };

  const auth: AuthRepo = {
    async getSession(): Promise<AuthSession | null> {
      if (simulateAuthError) {
        throw new Error('not_authorised');
      }
      if (!activeRole) return null;
      return {
        user: activeRole === 'owner' ? MOCK_OWNER_USER : MOCK_CO_OWNER_USER,
        isAuthenticated: true,
      };
    },
    async signInMock(role: WorkspaceRole): Promise<AuthSession> {
      if (simulateAuthError) {
        throw new Error('not_authorised');
      }
      activeRole = role;
      return {
        user: role === 'owner' ? MOCK_OWNER_USER : MOCK_CO_OWNER_USER,
        isAuthenticated: true,
      };
    },
    async signOut(): Promise<void> {
      activeRole = null;
    },
  };

  const workspace: WorkspaceRepo = {
    async listWorkspaces() {
      maybeThrow();
      if (simulateWorkspaceError) {
        throw new Error('not_authorised');
      }
      const role = activeRole ?? 'owner';
      return MOCK_WORKSPACES.map((w) => ({ ...w, role }));
    },
    async getCurrentWorkspace(workspaceId: string) {
      maybeThrow();
      if (simulateWorkspaceError) {
        throw new Error('not_authorised');
      }
      const found = MOCK_WORKSPACES.find((w) => w.id === workspaceId);
      if (!found) return null;
      return { ...found, role: activeRole ?? 'owner' };
    },
  };

  const property: PropertyRepo = {
    async listProperties(workspaceId: string) {
      maybeThrow();
      return MOCK_PROPERTIES.filter((p) => p.workspaceId === workspaceId);
    },
    async listUnits(propertyId: string) {
      maybeThrow();
      return MOCK_UNITS.filter((u) => u.propertyId === propertyId);
    },
  };

  const tenant: TenantRepo = {
    async listTenants(workspaceId: string) {
      maybeThrow();
      return MOCK_TENANTS.filter((t) => t.workspaceId === workspaceId);
    },
    async listAccounts(workspaceId: string) {
      maybeThrow();
      return MOCK_ACCOUNTS.filter((a) => a.workspaceId === workspaceId);
    },
  };

  const billing: BillingRepo = {
    async listBillStatuses(workspaceId: string) {
      maybeThrow();
      return MOCK_BILL_STATUSES.filter((b) => b.workspaceId === workspaceId);
    },
  };

  const money: MoneyRepo = {
    async listPayments(workspaceId: string) {
      maybeThrow();
      return MOCK_PAYMENTS.filter((p) => p.workspaceId === workspaceId);
    },
  };

  const meter: MeterRepo = {
    async listMeters(workspaceId: string) {
      maybeThrow();
      return MOCK_METERS.filter((m) => m.workspaceId === workspaceId);
    },
    async listReadingHistory(meterId: string) {
      maybeThrow();
      return MOCK_METER_READINGS.filter((r) => r.meterId === meterId);
    },
  };

  const portal: PortalRepo = {
    async getPortalPlaceholder() {
      return {
        tokenStatus: 'placeholder',
        messageKey: 'portal.placeholderNotice',
      };
    },
  };

  return { auth, workspace, property, tenant, billing, money, meter, portal };
}
