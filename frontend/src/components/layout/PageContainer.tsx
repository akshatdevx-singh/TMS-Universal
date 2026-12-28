import type { ReactNode } from 'react';

export function PageContainer({
  title,
  subtitle,
  children,
}: {
  title: string;
  subtitle?: string;
  children: ReactNode;
}) {
  return (
    <section className="space-y-4 px-4 py-4">
      <header className="space-y-1">
        <h1 className="text-xl font-semibold tracking-tight text-[var(--tms-text)]">{title}</h1>
        {subtitle ? (
          <p className="text-sm text-[var(--tms-text-muted)]">{subtitle}</p>
        ) : null}
      </header>
      {children}
    </section>
  );
}
