import type { ReactNode } from 'react';
import { BottomNav } from './BottomNav';
import { TopHeader } from './TopHeader';

export function AppShell({
  children,
  showBottomNav = true,
}: {
  children: ReactNode;
  showBottomNav?: boolean;
}) {
  return (
    <div className="min-h-dvh bg-[var(--tms-bg)] text-[var(--tms-text)]">
      <TopHeader />
      <main className="mx-auto w-full max-w-[480px] pb-24">{children}</main>
      {showBottomNav ? <BottomNav /> : null}
    </div>
  );
}
