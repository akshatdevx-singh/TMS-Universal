import { Loader2 } from 'lucide-react';
import { useI18n } from '../../hooks/useI18n';
import { SkeletonList } from './SkeletonList';

export function LoadingState({ rows = 3 }: { rows?: number }) {
  const { t } = useI18n();

  return (
    <div role="status" aria-live="polite" className="space-y-3">
      <div className="flex items-center gap-2 text-sm text-[var(--tms-text-muted)]">
        <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
        <span>{t('states.loading')}</span>
      </div>
      <SkeletonList count={rows} />
    </div>
  );
}
