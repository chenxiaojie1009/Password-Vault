/**
 * 设计令牌 — 与前端 theme.ts / index.css 对齐
 * 4px 基准间距阶梯、三级圆角、两级阴影、主色渐变
 */
export class Theme {
  static readonly PRIMARY: string = '#3b82f6';
  static readonly PRIMARY_DARK: string = '#6366f1';
  static readonly PRIMARY_GRADIENT: string = '#3b82f6,#8b5cf6';
  static readonly BG_PAGE: string = '#f4f6fb';
  static readonly BG_CARD: string = '#ffffff';
  static readonly BG_SIDEBAR: string = '#0b1225';
  static readonly TEXT: string = '#1e293b';
  static readonly TEXT_SUB: string = '#475569';
  static readonly TEXT_MUTED: string = '#94a3b8';
  static readonly LINE: string = '#eaeef6';
  static readonly LINE_STRONG: string = '#cbd5e1';
  static readonly SUCCESS: string = '#10b981';
  static readonly WARNING: string = '#f59e0b';
  static readonly ERROR: string = '#ef4444';
  static readonly INFO: string = '#06b6d4';
  static readonly RADIUS_SM: number = 8;
  static readonly RADIUS_MD: number = 12;
  static readonly RADIUS_LG: number = 16;
  static readonly RADIUS_XL: number = 22;
  static readonly SHADOW: ShadowOptions = { radius: 18, color: 'rgba(15,23,42,0.10)', offsetX: 0, offsetY: 6 };
  static readonly SHADOW_LG: ShadowOptions = { radius: 32, color: 'rgba(30,41,82,0.16)', offsetX: 0, offsetY: 14 };
  static readonly FONT: string = 'HarmonyOS Sans';
  static readonly MONO: string = 'HarmonyOS Sans';
}

/** 等级色 */
export function levelColor(level: string): string {
  const m: Record<string, string> = {
    '一级设备': '#3b82f6',
    '二级设备': '#10b981',
    '三级设备': '#f59e0b',
    '四级设备': '#ef4444',
  };
  return m[level] ?? '#94a3b8';
}

/** 角色色 */
export function roleColor(role: string): string {
  const m: Record<string, string> = {
    'admin': '#ef4444',
    'operator': '#f59e0b',
    'editor': '#3b82f6',
    'viewer': '#10b981',
  };
  return m[role] ?? '#94a3b8';
}

/** 类型色 */
export function typeColor(type: string): string {
  const m: Record<string, string> = {
    '服务器': '#3b82f6',
    '交换机': '#10b981',
    '纵加设备': '#f59e0b',
    '路由器': '#8b5cf6',
    '防火墙': '#ef4444',
    '存储设备': '#06b6d4',
    '工作站': '#6366f1',
    '其他': '#94a3b8',
  };
  return m[type] ?? '#94a3b8';
}

/** 类型渐变（ArkUI linearGradient 用 逗号分隔 颜色对） */
export function typeGradient(type: string): string {
  const m: Record<string, string> = {
    '服务器': '#3b82f6,#6366f1',
    '交换机': '#10b981,#059669',
    '纵加设备': '#f59e0b,#ea580c',
    '路由器': '#8b5cf6,#6d28d9',
    '防火墙': '#ef4444,#dc2626',
    '存储设备': '#06b6d4,#0891b2',
    '工作站': '#6366f1,#4338ca',
    '其他': '#94a3b8,#64748b',
  };
  return m[type] ?? '#94a3b8,#64748b';
}

/** 类型首字母图标（替代 emoji，更专业） */
export function typeIcon(type: string): string {
  const m: Record<string, string> = {
    '服务器': 'SV',
    '交换机': 'SW',
    '纵加设备': 'CL',
    '路由器': 'RT',
    '防火墙': 'FW',
    '存储设备': 'ST',
    '工作站': 'WS',
    '其他': 'OT',
  };
  return m[type] ?? 'OT';
}
