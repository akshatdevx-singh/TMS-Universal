import { describe, expect, it } from 'vitest';
import { createMockServices } from '../services/mock/mockRepositories';

describe('mock repositories', () => {
  it('defaults to unauthenticated session on first launch', async () => {
    const services = createMockServices();
    expect(await services.auth.getSession()).toBeNull();
  });

  it('returns deterministic mock workspace, properties, tenants, bills, and meters', async () => {
    const services = createMockServices({ initialRole: 'owner' });
    const workspaces = await services.workspace.listWorkspaces();
    expect(workspaces).toHaveLength(1);
    expect(workspaces[0]?.role).toBe('owner');

    const wid = workspaces[0]!.id;
    const [properties, tenants, bills, meters] = await Promise.all([
      services.property.listProperties(wid),
      services.tenant.listTenants(wid),
      services.billing.listBillStatuses(wid),
      services.meter.listMeters(wid),
    ]);

    expect(properties.length).toBeGreaterThan(0);
    expect(tenants.length).toBeGreaterThan(0);
    expect(tenants.every((t) => t.primaryPhone.startsWith('000-DEMO-'))).toBe(true);
    expect(bills.length).toBeGreaterThan(0);
    expect(meters.length).toBeGreaterThan(0);
  });

  it('supports mock auth role switching and sign-out', async () => {
    const services = createMockServices();
    expect(await services.auth.getSession()).toBeNull();

    const coOwner = await services.auth.signInMock!('co_owner');
    expect(coOwner.isAuthenticated).toBe(true);
    const workspaces = await services.workspace.listWorkspaces();
    expect(workspaces[0]?.role).toBe('co_owner');

    await services.auth.signOut();
    expect(await services.auth.getSession()).toBeNull();
  });

  it('returns placeholder for portal without calling external APIs', async () => {
    const services = createMockServices();
    const portal = await services.portal.getPortalPlaceholder('sample-token');
    expect(portal.tokenStatus).toBe('placeholder');
  });

  it('simulates backend error when configured', async () => {
    const services = createMockServices({ simulateError: true });
    await expect(services.property.listProperties('any')).rejects.toThrow('not_authorised');
  });
});
