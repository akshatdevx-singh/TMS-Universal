import { useQuery } from '@tanstack/react-query';
import { EmptyState } from '../../components/feedback/EmptyState';
import { ErrorBanner } from '../../components/feedback/ErrorBanner';
import { LoadingState } from '../../components/feedback/LoadingState';
import { PageContainer } from '../../components/layout/PageContainer';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';
import { useServices } from '../../hooks/useServices';

export function PropertiesScreen() {
  const { t } = useI18n();
  const { workspace } = useAuth();
  const services = useServices();

  const propertiesQuery = useQuery({
    queryKey: ['properties', workspace?.id],
    enabled: Boolean(workspace?.id),
    queryFn: () => services.property.listProperties(workspace!.id),
  });

  return (
    <PageContainer title={t('properties.title')} subtitle={t('properties.subtitle')}>
      {propertiesQuery.isLoading ? <LoadingState /> : null}
      {propertiesQuery.isError ? (
        <ErrorBanner
          errorCode={
            propertiesQuery.error instanceof Error ? propertiesQuery.error.message : 'unknown'
          }
          onRetry={() => void propertiesQuery.refetch()}
        />
      ) : null}
      {propertiesQuery.data && propertiesQuery.data.length === 0 ? <EmptyState /> : null}
      {propertiesQuery.data && propertiesQuery.data.length > 0 ? (
        <ul className="space-y-3">
          {propertiesQuery.data.map((prop) => (
            <li
              key={prop.id}
              className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4"
            >
              <div className="flex items-center justify-between gap-2">
                <p className="font-semibold text-[var(--tms-text)]">{prop.name}</p>
                <span className="rounded-full bg-[var(--tms-surface-muted)] px-2.5 py-0.5 text-xs font-medium text-[var(--tms-text-muted)]">
                  {t(`properties.structure.${prop.structure}`)}
                </span>
              </div>
              {prop.city ? (
                <p className="mt-1 text-xs text-[var(--tms-text-muted)]">
                  {prop.address ? `${prop.address}, ` : ''}
                  {prop.city}
                </p>
              ) : null}
            </li>
          ))}
        </ul>
      ) : null}
    </PageContainer>
  );
}
