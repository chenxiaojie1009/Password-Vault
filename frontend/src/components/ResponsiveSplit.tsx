import { useEffect, type ReactNode } from 'react';

/**
 * 只有设备详情打开时，残留的 WebView 宽视口才切为完整的单页详情；
 * 常规窄屏和触屏横屏由响应式路由直接进入专用详情页。
 */
export default function ResponsiveSplit({ list, detail }: { list: ReactNode; detail: ReactNode }) {
  useEffect(() => {
    const root = document.documentElement;
    const query = window.matchMedia('(min-width: 992px)');
    const sync = () => {
      root.dataset.detailMode = !query.matches || root.clientWidth < 900 ? 'single' : 'split';
    };
    sync();
    query.addEventListener('change', sync);
    window.addEventListener('resize', sync);
    return () => {
      query.removeEventListener('change', sync);
      window.removeEventListener('resize', sync);
      delete root.dataset.detailMode;
    };
  }, []);

  return (
    <div className="detail-split">
      <aside className="detail-list-pane">{list}</aside>
      <section className="detail-pane" aria-label="设备详细页">{detail}</section>
    </div>
  );
}
