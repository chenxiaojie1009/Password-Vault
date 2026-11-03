import { useCallback, useEffect, useRef, useState } from 'react';

/**
 * 敏感密码查看状态：按需解密、自动隐藏、离开页面时清空内存中的明文。
 * 默认 30 秒后自动隐藏并丢弃已解密的值，降低肩窥与内存泄漏风险。
 */
export function useSecretReveal(autoHideMs = 30000) {
  const [values, setValues] = useState<Record<number, string>>({});
  const [visible, setVisible] = useState<Record<number, boolean>>({});
  const timers = useRef<Record<number, number>>({});

  const clearTimer = useCallback((id: number) => {
    const timer = timers.current[id];
    if (timer) {
      window.clearTimeout(timer);
      delete timers.current[id];
    }
  }, []);

  const hide = useCallback(
    (id: number) => {
      clearTimer(id);
      setVisible((prev) => ({ ...prev, [id]: false }));
    },
    [clearTimer],
  );

  const expire = useCallback(
    (id: number) => {
      clearTimer(id);
      setVisible((prev) => ({ ...prev, [id]: false }));
      setValues((prev) => {
        const next = { ...prev };
        delete next[id];
        return next;
      });
    },
    [clearTimer],
  );

  const reveal = useCallback(
    async (id: number, loader: () => Promise<string>): Promise<string> => {
      const cached = values[id];
      if (cached !== undefined) return cached;
      try {
        const value = await loader();
        if (value) setValues((prev) => ({ ...prev, [id]: value }));
        return value;
      } catch {
        return '';
      }
    },
    [values],
  );

  const toggle = useCallback(
    async (id: number, loader: () => Promise<string>): Promise<void> => {
      if (visible[id]) {
        hide(id);
        return;
      }
      const value = await reveal(id, loader);
      if (!value) return;
      setVisible((prev) => ({ ...prev, [id]: true }));
      clearTimer(id);
      timers.current[id] = window.setTimeout(() => expire(id), autoHideMs);
    },
    [visible, reveal, hide, expire, clearTimer, autoHideMs],
  );

  const reset = useCallback(() => {
    Object.keys(timers.current).forEach((key) => {
      window.clearTimeout(timers.current[Number(key)]);
    });
    timers.current = {};
    setValues({});
    setVisible({});
  }, []);

  useEffect(() => reset, [reset]);

  return { values, visible, reveal, toggle, hide, reset };
}