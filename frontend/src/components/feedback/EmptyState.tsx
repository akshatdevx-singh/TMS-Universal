import { Inbox } from 'lucide-react';
import { useI18n } from '../../hooks/useI18n';

export function EmptyState({
  title,
  description,
}: {
  title?: string;
  description?: string;
}) {
  const { t } = useI18n();

  return (
    <div
      role="status"
      className="flex flex-col items-center justify-center rounded-xl border border-dashed border-[var(--tms-border)] bg-[var(--tms-surface)] p-6 text-center"
    >
      <Inbox className="mb-2 h-8 w-8 text-[var(--tms-text-muted)]" aria-hidden="true" />
      <p className="text-sm font-semibold text-[var(--tms-text)]">
        {title ?? t('states.emptyTitle')}
      </p>
      <p className="mt-1 text-xs text-[var(--tms-text-muted)]">
        {description ?? t('states.emptyDescription')}
      </p>
    </div>
  );
}
