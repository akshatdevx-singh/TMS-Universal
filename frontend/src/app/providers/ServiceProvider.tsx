import { useMemo, type ReactNode } from 'react';
import { createMockServices } from '../../services/mock/mockRepositories';
import type { ServiceRegistry } from '../../services/repositories';
import { ServiceContext } from './contexts';

export function ServiceProvider({
  children,
  services,
}: {
  children: ReactNode;
  services?: ServiceRegistry;
}) {
  const registry = useMemo(() => services ?? createMockServices(), [services]);
  return <ServiceContext.Provider value={registry}>{children}</ServiceContext.Provider>;
}
