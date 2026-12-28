import { useQuery } from '@tanstack/react-query';
import { EmptyState } from '../../components/feedback/EmptyState';
import { ErrorBanner } from '../../components/feedback/ErrorBanner';
import { LoadingState } from '../../components/feedback/LoadingState';
import { PageContainer } from '../../components/layout/PageContainer';
import { formatDateIST, formatINR } from '../../domain/format';
import { useAuth } from '../../hooks/useAuth';
import { useI18n } from '../../hooks/useI18n';
import { useServices } from '../../hooks/useServices';

export function MoneyScreen() {
  const { language, t } = useI18n();
  const { workspace } = useAuth();
  const services = useServices();

  const billsQuery = useQuery({
    queryKey: ['bill-statuses', workspace?.id],
    enabled: Boolean(workspace?.id),
    queryFn: () => services.billing.listBillStatuses(workspace!.id),
  });

  return (
    <PageContainer title={t('money.title')} subtitle={t('money.subtitle')}>
      {billsQuery.isLoading ? <LoadingState /> : null}
      {billsQuery.isError ? (
        <ErrorBanner
          errorCode={billsQuery.error instanceof Error ? billsQuery.error.message : 'unknown'}
          onRetry={() => void billsQuery.refetch()}
        />
      ) : null}
      {billsQuery.data && billsQuery.data.length === 0 ? <EmptyState /> : null}
      {billsQuery.data && billsQuery.data.length > 0 ? (
        <ul className="space-y-3">
          {billsQuery.data.map((bill) => (
            <li
              key={bill.id}
              className="rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4"
            >
              <div className="flex items-center justify-between gap-2">
                <p className="font-semibold text-[var(--tms-text)]">
                  {formatINR(bill.total)}
                </p>
                <div className="flex items-center gap-1.5">
                  {bill.overdue ? (
                    <span className="rounded-full bg-[var(--tms-danger-bg)] px-2 py-0.5 text-xs font-medium text-[var(--tms-danger)]">
                      {t('money.overdue')}
                    </span>
                  ) : null}
                  <span className="rounded-full bg-[var(--tms-surface-muted)] px-2.5 py-0.5 text-xs font-medium text-[var(--tms-text-muted)]">
                    {t(`money.billStatus.${bill.payStatus}`)}
                  </span>
                </div>
              </div>
              <p className="mt-1 text-xs text-[var(--tms-text-muted)]">
                {formatDateIST(bill.dueDate, language)}
              </p>
            </li>
          ))}
        </ul>
      ) : null}
    </PageContainer>
  );
}
