export function SkeletonList({ count = 3 }: { count?: number }) {
  return (
    <div className="space-y-3" aria-hidden="true">
      {Array.from({ length: count }).map((_, idx) => (
        <div
          key={idx}
          className="h-16 animate-pulse rounded-xl border border-[var(--tms-border)] bg-[var(--tms-surface)] p-4"
        >
          <div className="h-3 w-1/3 rounded bg-[var(--tms-surface-muted)]" />
          <div className="mt-2 h-3 w-2/3 rounded bg-[var(--tms-surface-muted)]" />
        </div>
      ))}
    </div>
  );
}
