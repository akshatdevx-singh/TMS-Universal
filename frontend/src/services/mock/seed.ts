import type {
  BillStatusItem,
  MeterReadingHistoryItem,
  MeterSummary,
  MockUser,
  PaymentItem,
  Property,
  RentAccountSummary,
  TenantProfileSummary,
  UnitSummary,
  Workspace,
} from '../types';

export const MOCK_OWNER_USER: MockUser = {
  id: '00000000-0000-0000-0000-000000000001',
  email: 'owner.demo@example.invalid',
  displayName: 'Demo Owner',
};

export const MOCK_CO_OWNER_USER: MockUser = {
  id: '00000000-0000-0000-0000-000000000002',
  email: 'coowner.demo@example.invalid',
  displayName: 'Demo Co-Owner',
};

export const MOCK_WORKSPACES: Workspace[] = [
  {
    id: '10000000-0000-0000-0000-000000000001',
    name: 'Demo Niwas Workspace',
    ownerId: MOCK_OWNER_USER.id,
    role: 'owner',
    upiId: 'demo-only@example.invalid',
    upiName: 'Demo Landlord',
    deletedAt: null,
  },
];

export const MOCK_PROPERTIES: Property[] = [
  {
    id: '20000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    name: 'Demo Residency Block A',
    address: '12 Sample Lane',
    city: 'Jaipur',
    state: 'Rajasthan',
    pin: '302001',
    structure: 'room',
    elecRate: 8.5,
    waterRate: 15,
    archivedAt: null,
  },
  {
    id: '20000000-0000-0000-0000-000000000002',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    name: 'Demo Annex Block B',
    address: '45 Example Road',
    city: 'Jaipur',
    state: 'Rajasthan',
    pin: '302002',
    structure: 'mixed',
    elecRate: 9,
    waterRate: 0,
    archivedAt: null,
  },
];

export const MOCK_UNITS: UnitSummary[] = [
  {
    id: '30000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    floorId: null,
    name: 'Room 101',
    scope: 'room',
    defaultRent: 7500,
    elecMode: 'meter',
    elecFixed: 0,
    waterMode: 'common',
    isOccupied: true,
    archivedAt: null,
  },
  {
    id: '30000000-0000-0000-0000-000000000002',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    floorId: null,
    name: 'Room 102',
    scope: 'room',
    defaultRent: 8000,
    elecMode: 'meter',
    elecFixed: 0,
    waterMode: 'common',
    isOccupied: false,
    archivedAt: null,
  },
];

/**
 * Fictional, non-dialable placeholder phone values for mock UI display only.
 * Note: Production `tenant_phones` enforces `^[1-9][0-9]{9,14}$` in `01_schema.sql:33`.
 */
export const MOCK_TENANTS: TenantProfileSummary[] = [
  {
    id: '40000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    fullName: 'Aarav Test Tenant',
    language: 'hi',
    primaryPhone: '000-DEMO-0001',
    additionalPhone: null,
    archivedAt: null,
  },
  {
    id: '40000000-0000-0000-0000-000000000002',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    fullName: 'Meera Exited Tenant',
    language: 'en',
    primaryPhone: '000-DEMO-0002',
    additionalPhone: null,
    archivedAt: null,
  },
];

export const MOCK_ACCOUNTS: RentAccountSummary[] = [
  {
    id: '50000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    tenantId: MOCK_TENANTS[0]!.id,
    unitId: MOCK_UNITS[0]!.id,
    joinedOn: '2026-10-01',
    billingAnchor: '2026-10-01',
    rent: 7500,
    occupants: 2,
    deposit: 15000,
    status: 'active',
    departureOn: null,
    exitedOn: null,
    refundDue: 0,
  },
  {
    id: '50000000-0000-0000-0000-000000000002',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    tenantId: MOCK_TENANTS[1]!.id,
    unitId: MOCK_UNITS[1]!.id,
    joinedOn: '2026-08-01',
    billingAnchor: '2026-08-01',
    rent: 8000,
    occupants: 1,
    deposit: 8000,
    status: 'settlement_pending',
    departureOn: '2026-12-15',
    exitedOn: '2026-12-15',
    refundDue: 5500,
  },
];

/** Static pre-computed view rows matching backend `bill_status` shape. */
export const MOCK_BILL_STATUSES: BillStatusItem[] = [
  {
    id: '60000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    accountId: MOCK_ACCOUNTS[0]!.id,
    kind: 'cycle',
    cycleNo: 2,
    billDate: '2026-12-01',
    dueDate: '2026-12-11',
    status: 'active',
    total: 8650,
    paid: 5000,
    balance: 3650,
    payStatus: 'partial',
    overdue: true,
  },
  {
    id: '60000000-0000-0000-0000-000000000002',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    accountId: MOCK_ACCOUNTS[0]!.id,
    kind: 'cycle',
    cycleNo: 1,
    billDate: '2026-11-01',
    dueDate: '2026-11-11',
    status: 'active',
    total: 8100,
    paid: 8100,
    balance: 0,
    payStatus: 'paid',
    overdue: false,
  },
];

export const MOCK_PAYMENTS: PaymentItem[] = [
  {
    id: '70000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    tenantId: MOCK_TENANTS[0]!.id,
    accountId: MOCK_ACCOUNTS[0]!.id,
    source: 'received',
    amount: 5000,
    mode: 'upi',
    paidOn: '2026-12-05',
    reference: 'UPI-DEMO-001',
    incorrectReason: null,
  },
];

export const MOCK_METERS: MeterSummary[] = [
  {
    id: '80000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    utility: 'electricity',
    isCommon: false,
    label: 'R101-ELEC',
    retiredAt: null,
  },
  {
    id: '80000000-0000-0000-0000-000000000002',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    propertyId: MOCK_PROPERTIES[0]!.id,
    utility: 'water',
    isCommon: true,
    label: 'BLOCK-A-WATER',
    retiredAt: null,
  },
];

export const MOCK_METER_READINGS: MeterReadingHistoryItem[] = [
  {
    readingId: '90000000-0000-0000-0000-000000000001',
    workspaceId: MOCK_WORKSPACES[0]!.id,
    meterId: MOCK_METERS[0]!.id,
    readAt: '2026-12-01T12:00:00+05:30',
    originallyEntered: 1240,
    effectiveValue: 1240,
    corrections: 0,
  },
];
