import { Spin } from 'antd';

/** 路由懒加载 / 页面切换时的统一占位 */
export default function PageLoading({ full = false }: { full?: boolean }) {
  return (
    <div className="page-loading" style={full ? { minHeight: '100vh' } : undefined}>
      <Spin size="large" />
      <span>正在加载页面…</span>
    </div>
  );
}