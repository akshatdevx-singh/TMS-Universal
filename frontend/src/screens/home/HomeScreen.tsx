import { useQuery } from '@tanstack/react-query';
import { ErrorBanner } from '../../components/feedback/ErrorBanner';
import { LoadingState } from '../../components/feedback/LoadingState';
import { PageContainer } from '../../components/layout/PageContainer';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';
import { useServices } from '../../hooks/useServices';

export function HomeScreen() {
  const { t } = useI18n();
  const { workspace } = useAuth();
  const services = useServices();

  const summaryQuery = useQuery({
    queryKey: ['m1-home-summary', workspace?.id],
    enabled: Boolean(workspace?.id),
    queryFn: async () => {
      const wid = workspace!.id;
      const [properties, accounts, bills] = await Promise.all([
        services.property.listProperties(wid),
        services.tenant.listAccounts(wid),
        services.billing.listBillStatuses(wid),
      ]);
      return {
        propertyCount: properties.length,
        activeAccountCount: accounts.filter((a) => a.status === 'active').length,
        openBillCount: bills.filter((b) => b.payStatus !== 'paid' && b.payStatus !== 'cancelled')
          .length,
      };
    },
  });

  return (
    <PageContainer title={t('home.title')} subtitle={t('home.subtitle')}>
      {summaryQuery.isLoading ? <LoadingState rows={2} /> : null}
      {summaryQuery.isError ? (
        <ErrorBanner
          errorCode={summaryQuery.error instanceof Error ? summaryQuery.error.message : 'unknown'}
          onRetry={() => void summaryQuery.refetch()}
        />
      ) : null}
      {summaryQuery.data ? (
        <div className="grid grid-cols-3 gap-2.5">
          <div className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-3">
            <p className="text-xs text-[var(--tms-text-muted)]">{t('home.propertiesCount')}</p>
            <p className="mt-1 text-lg font-bold">{summaryQuery.data.propertyCount}</p>
          </div>
          <div className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-3">
            <p className="text-xs text-[var(--tms-text-muted)]">{t('home.activeAccounts')}</p>
            <p className="mt-1 text-lg font-bold">{summaryQuery.data.activeAccountCount}</p>
          </div>
          <div className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-3">
            <p className="text-xs text-[var(--tms-text-muted)]">{t('home.pendingBills')}</p>
            <p className="mt-1 text-lg font-bold">{summaryQuery.data.openBillCount}</p>
          </div>
        </div>
      ) : null}
    </PageContainer>
  );
}
