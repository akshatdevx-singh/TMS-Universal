import { useContext } from 'react';
import { ServiceContext } from '../app/providers/contexts';

export function useServices() {
  const ctx = useContext(ServiceContext);
  if (!ctx) {
    throw new Error('useServices must be used inside ServiceProvider');
  }
  return ctx;
}
