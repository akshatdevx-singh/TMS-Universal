export type WorkspaceRole = 'owner' | 'co_owner';
export type AppLanguage = 'en' | 'hi';

export type PropertyStructure = 'entire' | 'floor' | 'room' | 'mixed';
export type UnitScope = 'building' | 'floor' | 'room';
export type ElecMode = 'meter' | 'manual' | 'fixed' | 'included';
export type WaterMode = 'meter' | 'common' | 'manual';
export type RentPolicyKind = 'advance' | 'arrears';

export type AccountStatus = 'active' | 'settlement_pending' | 'closed';
export type BillKind = 'cycle' | 'opening' | 'transfer' | 'final' | 'adjustment';
export type BillStatus = 'active' | 'cancelled';
export type PayStatus = 'paid' | 'partial' | 'pending' | 'cancelled';
export type PaymentMode = 'cash' | 'upi' | 'bank';
export type PaymentSource =
  | 'received'
  | 'deposit'
  | 'transfer'
  | 'opening_credit'
  | 'prepaid_adjustment'
  | 'correction_credit';

export interface MockUser {
  id: string;
  email: string;
  displayName: string;
}

export interface AuthSession {
  user: MockUser;
  isAuthenticated: boolean;
}

export interface Workspace {
  id: string;
  name: string;
  ownerId: string;
  role: WorkspaceRole;
  upiId: string | null;
  upiName: string | null;
  deletedAt: string | null;
}

export interface Property {
  id: string;
  workspaceId: string;
  name: string;
  address: string | null;
  city: string | null;
  state: string | null;
  pin: string | null;
  structure: PropertyStructure;
  elecRate: number;
  waterRate: number;
  archivedAt: string | null;
}

export interface UnitSummary {
  id: string;
  workspaceId: string;
  propertyId: string;
  floorId: string | null;
  name: string;
  scope: UnitScope;
  defaultRent: number;
  elecMode: ElecMode;
  elecFixed: number;
  waterMode: WaterMode;
  isOccupied: boolean;
  archivedAt: string | null;
}

export interface TenantProfileSummary {
  id: string;
  workspaceId: string;
  propertyId: string;
  fullName: string;
  language: AppLanguage;
  primaryPhone: string;
  additionalPhone: string | null;
  archivedAt: string | null;
}

export interface RentAccountSummary {
  id: string;
  workspaceId: string;
  propertyId: string;
  tenantId: string;
  unitId: string;
  joinedOn: string;
  billingAnchor: string;
  rent: number;
  occupants: number;
  deposit: number;
  status: AccountStatus;
  departureOn: string | null;
  exitedOn: string | null;
  refundDue: number;
}

/** Mirrors backend `bill_status` view — totals/balances come from backend, never calculated in UI. */
export interface BillStatusItem {
  id: string;
  workspaceId: string;
  accountId: string;
  kind: BillKind;
  cycleNo: number | null;
  billDate: string;
  dueDate: string;
  status: BillStatus;
  total: number;
  paid: number;
  balance: number;
  payStatus: PayStatus;
  overdue: boolean;
}

export interface PaymentItem {
  id: string;
  workspaceId: string;
  tenantId: string;
  accountId: string | null;
  source: PaymentSource;
  amount: number;
  mode: PaymentMode | null;
  paidOn: string;
  reference: string | null;
  incorrectReason: string | null;
}

export interface MeterSummary {
  id: string;
  workspaceId: string;
  propertyId: string;
  utility: 'electricity' | 'water';
  isCommon: boolean;
  label: string;
  retiredAt: string | null;
}

export interface MeterReadingHistoryItem {
  readingId: string;
  workspaceId: string;
  meterId: string;
  readAt: string;
  originallyEntered: number;
  effectiveValue: number;
  corrections: number;
}

export interface PortalPreviewPlaceholder {
  tokenStatus: 'placeholder';
  messageKey: 'portal.placeholderNotice';
}
