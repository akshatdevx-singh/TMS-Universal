import type {
  AuthSession,
  BillStatusItem,
  MeterReadingHistoryItem,
  MeterSummary,
  PaymentItem,
  PortalPreviewPlaceholder,
  Property,
  RentAccountSummary,
  TenantProfileSummary,
  UnitSummary,
  Workspace,
  WorkspaceRole,
} from './types';

export interface AuthRepo {
  getSession(): Promise<AuthSession | null>;
  signOut(): Promise<void>;
  /** Mock-only demo sign-in for Milestone 1 before auth method is decided. */
  signInMock?: (role: WorkspaceRole) => Promise<AuthSession>;
}

export interface WorkspaceRepo {
  listWorkspaces(): Promise<Workspace[]>;
  getCurrentWorkspace(workspaceId: string): Promise<Workspace | null>;
}

export interface PropertyRepo {
  listProperties(workspaceId: string): Promise<Property[]>;
  listUnits(propertyId: string): Promise<UnitSummary[]>;
}

export interface TenantRepo {
  listTenants(workspaceId: string): Promise<TenantProfileSummary[]>;
  listAccounts(workspaceId: string): Promise<RentAccountSummary[]>;
}

export interface BillingRepo {
  listBillStatuses(workspaceId: string): Promise<BillStatusItem[]>;
}

export interface MoneyRepo {
  listPayments(workspaceId: string): Promise<PaymentItem[]>;
}

export interface MeterRepo {
  listMeters(workspaceId: string): Promise<MeterSummary[]>;
  listReadingHistory(meterId: string): Promise<MeterReadingHistoryItem[]>;
}

export interface PortalRepo {
  /** Placeholder only — real Edge Function HTTP contract is not yet in the repository. */
  getPortalPlaceholder(token: string): Promise<PortalPreviewPlaceholder>;
}

export interface ServiceRegistry {
  auth: AuthRepo;
  workspace: WorkspaceRepo;
  property: PropertyRepo;
  tenant: TenantRepo;
  billing: BillingRepo;
  money: MoneyRepo;
  meter: MeterRepo;
  portal: PortalRepo;
}
