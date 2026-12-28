import { useQuery } from '@tanstack/react-query';
import { EmptyState } from '../../components/feedback/EmptyState';
import { ErrorBanner } from '../../components/feedback/ErrorBanner';
import { LoadingState } from '../../components/feedback/LoadingState';
import { PageContainer } from '../../components/layout/PageContainer';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';
import { useServices } from '../../hooks/useServices';

export function TenantsScreen() {
  const { t } = useI18n();
  const { workspace } = useAuth();
  const services = useServices();

  const tenantsQuery = useQuery({
    queryKey: ['tenants', workspace?.id],
    enabled: Boolean(workspace?.id),
    queryFn: () => services.tenant.listTenants(workspace!.id),
  });

  return (
    <PageContainer title={t('tenants.title')} subtitle={t('tenants.subtitle')}>
      {tenantsQuery.isLoading ? <LoadingState /> : null}
      {tenantsQuery.isError ? (
        <ErrorBanner
          errorCode={tenantsQuery.error instanceof Error ? tenantsQuery.error.message : 'unknown'}
          onRetry={() => void tenantsQuery.refetch()}
        />
      ) : null}
      {tenantsQuery.data && tenantsQuery.data.length === 0 ? <EmptyState /> : null}
      {tenantsQuery.data && tenantsQuery.data.length > 0 ? (
        <ul className="space-y-3">
          {tenantsQuery.data.map((tenant) => (
            <li
              key={tenant.id}
              className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4"
            >
              <div className="flex items-center justify-between gap-2">
                <p className="font-semibold text-[var(--tms-text)]">{tenant.fullName}</p>
                <span className="rounded-full bg-[var(--tms-surface-muted)] px-2 py-0.5 text-xs font-medium text-[var(--tms-text-muted)]">
                  {t(`tenants.language.${tenant.language}`)}
                </span>
              </div>
              <p className="mt-1 text-xs text-[var(--tms-text-muted)]">{tenant.primaryPhone}</p>
            </li>
          ))}
        </ul>
      ) : null}
    </PageContainer>
  );
}
