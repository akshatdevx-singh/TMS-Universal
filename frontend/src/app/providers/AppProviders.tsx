import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';
import type { ServiceRegistry } from '../../services/repositories';
import type { AppLanguage } from '../../services/types';
import { AuthProvider } from './AuthProvider';
import { I18nProvider } from './I18nProvider';
import { ServiceProvider } from './ServiceProvider';

export function AppProviders({
  children,
  services,
  initialLanguage,
}: {
  children: ReactNode;
  services?: ServiceRegistry;
  initialLanguage?: AppLanguage;
}) {
  const [queryClient] = useState(
    () =>
      new QueryClient({
        defaultOptions: {
          queries: {
            retry: false,
            staleTime: 30_000,
          },
        },
      }),
  );

  return (
    <QueryClientProvider client={queryClient}>
      <I18nProvider initialLanguage={initialLanguage}>
        <ServiceProvider services={services}>
          <AuthProvider>{children}</AuthProvider>
        </ServiceProvider>
      </I18nProvider>
    </QueryClientProvider>
  );
}
