import { useEffect, useState } from 'react';

/** Refreshes and filter changes supersede in-flight reads, including on unmount. */
export function usePageLoad(load: (signal: AbortSignal) => Promise<void>) {
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    const controller = new AbortController();
    const { signal } = controller;
    // Coalesce effect setup/cleanup before starting a request in strict mode.
    queueMicrotask(() => {
      if (!signal.aborted) void load(signal);
    });
    return () => controller.abort();
  }, [load, revision]);
  return () => setRevision(value => value + 1);
}
