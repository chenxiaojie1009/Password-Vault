/**
 * 全局常量 — 与前端 constants.tsx 保持一致
 */
import type { PasswordLevel } from './types';

/** 设备类型 → 标签色（AntD 色名映射为十六进制，ArkUI 无色名） */
export const TYPE_COLORS: Record<string, string> = {
  '服务器': '#3b82f6',
  '交换机': '#10b981',
  '纵加设备': '#f59e0b',
  '路由器': '#8b5cf6',
  '防火墙': '#ef4444',
  '存储设备': '#06b6d4',
  '工作站': '#6366f1',
  '其他': '#94a3b8',
};

/** 设备类型 → 主色（图表用） */
export const TYPE_HEX: Record<string, string> = {
  '服务器': '#3b82f6',
  '交换机': '#10b981',
  '纵加设备': '#f59e0b',
  '路由器': '#8b5cf6',
  '防火墙': '#ef4444',
  '存储设备': '#06b6d4',
  '工作站': '#6366f1',
  '其他': '#94a3b8',
};

/** 图表兜底色板 */
export const CHART_FALLBACK_HEX: string[] = [
  '#3b82f6', '#10b981', '#f59e0b', '#8b5cf6', '#ef4444', '#06b6d4', '#6366f1', '#ec4899',
];

/** 设备类型 → 渐变（卡片图标用，ArkUI 用 linearGradient 字符串） */
export const TYPE_GRADIENTS: Record<string, string> = {
  '服务器': '#3b82f6,#6366f1',
  '交换机': '#10b981,#059669',
  '纵加设备': '#f59e0b,#ea580c',
  '路由器': '#8b5cf6,#6d28d9',
  '防火墙': '#ef4444,#dc2626',
  '存储设备': '#06b6d4,#0891b2',
  '工作站': '#6366f1,#4338ca',
  '其他': '#94a3b8,#64748b',
};

/** 分级色 */
export const LEVEL_COLORS: Record<string, string> = {
  '一级设备': '#3b82f6',
  '二级设备': '#10b981',
  '三级设备': '#f59e0b',
  '四级设备': '#ef4444',
};

/** 角色色 */
export const ROLE_COLORS: Record<string, string> = {
  'admin': '#ef4444',
  'operator': '#f59e0b',
  'editor': '#3b82f6',
  'viewer': '#10b981',
};

/** 角色标签 */
export const ROLE_LABELS: Record<string, string> = {
  'admin': '管理员',
  'operator': '运维者',
  'editor': '编辑者',
  'viewer': '查看者',
};

/** 角色可创建最高等级 */
export const ROLE_MAX_LEVEL: Record<string, number> = { 'admin': 4, 'operator': 3, 'editor': 2, 'viewer': 1 };

/** 等级数字 */
export const LEVEL_NUM: Record<string, number> = { '一级设备': 1, '二级设备': 2, '三级设备': 3, '四级设备': 4 };

/** 全部等级 */
export const ALL_LEVELS: string[] = ['一级设备', '二级设备', '三级设备', '四级设备'];

/** 默认设备类型 */
export const DEFAULT_TYPES: string[] = ['服务器', '交换机', '纵加设备', '路由器', '防火墙', '存储设备', '工作站', '其他'];

/** 允许的附件扩展名 */
export const ALLOWED_FILE_EXTS: string[] = [
  '.doc', '.docx', '.xls', '.xlsx', '.pdf',
  '.ppt', '.pptx', '.txt', '.csv',
  '.png', '.jpg', '.jpeg', '.gif', '.bmp', '.webp', '.svg', '.ico', '.tif', '.tiff',
  '.zip', '.rar', '.7z', '.tar', '.gz', '.tgz', '.bz2', '.xz',
];

/** 操作类型 → 展示元数据 */
export interface ActionMeta { label: string; color: string; gradient: string; }

export const ACTION_META: Record<string, ActionMeta> = {
  'create': { label: '创建', color: '#10b981', gradient: '#10b981,#059669' },
  'update': { label: '修改', color: '#3b82f6', gradient: '#3b82f6,#6366f1' },
  'delete': { label: '删除', color: '#ef4444', gradient: '#ef4444,#dc2626' },
  'export': { label: '导出', color: '#f59e0b', gradient: '#f59e0b,#ea580c' },
  'import': { label: '导入', color: '#8b5cf6', gradient: '#8b5cf6,#6d28d9' },
  'login': { label: '登录', color: '#06b6d4', gradient: '#06b6d4,#0891b2' },
  'change_password': { label: '改密', color: '#6366f1', gradient: '#6366f1,#4338ca' },
  'upload': { label: '上传', color: '#0ea5e9', gradient: '#0ea5e9,#2563eb' },
  'create_user': { label: '创建用户', color: '#10b981', gradient: '#10b981,#0891b2' },
  'update_user': { label: '更新用户', color: '#3b82f6', gradient: '#3b82f6,#4f46e5' },
  'delete_user': { label: '删除用户', color: '#ef4444', gradient: '#ef4444,#be123c' },
  'reset_password': { label: '重置密码', color: '#f59e0b', gradient: '#f59e0b,#d97706' },
  'reveal_password': { label: '查看密码', color: '#f97316', gradient: '#f97316,#dc2626' },
  'reveal_password_history': { label: '查看历史密码', color: '#fb923c', gradient: '#fb923c,#dc2626' },
  'login_failed': { label: '登录失败', color: '#ef4444', gradient: '#ef4444,#991b1b' },
  'backup': { label: '备份', color: '#06b6d4', gradient: '#06b6d4,#2563eb' },
  'restore': { label: '还原', color: '#8b5cf6', gradient: '#8b5cf6,#6d28d9' },
  'upgrade': { label: '系统升级', color: '#8b5cf6', gradient: '#8b5cf6,#4338ca' },
};

export const ACTION_LABELS: Record<string, string> = (() => {
  const m: Record<string, string> = {};
  Object.keys(ACTION_META).forEach((k: string) => { m[k] = ACTION_META[k].label; });
  return m;
})();

export const ACTION_COLORS: Record<string, string> = (() => {
  const m: Record<string, string> = {};
  Object.keys(ACTION_META).forEach((k: string) => { m[k] = ACTION_META[k].color; });
  return m;
})();

/** 统计卡片渐变 */
export const STAT_GRADIENTS: Record<string, string> = {
  'blue': '#3b82f6,#6366f1',
  'mint': '#10b981,#3b82f6',
  'sunset': '#f59e0b,#ef4444',
  'candy': '#8b5cf6,#ec4899',
  'cyan': '#06b6d4,#3b82f6',
};

/** 主题主色 */
export const PRIMARY_COLOR: string = '#3b82f6';
export const PRIMARY_GRADIENT: string = '#3b82f6,#8b5cf6';

/** 默认服务器地址 */
export const DEFAULT_SERVER_URL: string = 'https://192.168.1.5:8000';

/** 密码自动隐藏时间（毫秒） */
export const SECRET_AUTO_HIDE_MS: number = 30000;

/** 角色可创建设备等级上限 */
export function roleMaxLevel(role: string): number {
  return ROLE_MAX_LEVEL[role] ?? 1;
}

/** 等级数字 */
export function deviceLevelNum(level: string): number {
  return LEVEL_NUM[level] ?? 1;
}

/** 当前角色可访问的等级列表 */
export function allowedLevels(role: string): string[] {
  const max = roleMaxLevel(role);
  return ALL_LEVELS.filter((_, i) => i + 1 <= max);
}

/** 是否可编辑设备 */
export function canEditDevice(role: string, deviceLevel: string): boolean {
  return deviceLevelNum(deviceLevel) <= roleMaxLevel(role);
}

/** 是否可导入设备 */
export function canImportDevices(role: string): boolean {
  return role === 'admin' || role === 'editor';
}

/** 是否可查看密码明文 */
export function canRevealSecrets(role: string): boolean {
  return role === 'admin' || role === 'operator';
}

/** 是否可管理/查看涉网设备 */
export function canManageNetworkDevices(role: string): boolean {
  return role === 'admin' || role === 'operator';
}

/** 密码强度等级元数据 */
export interface PasswordLevelMeta { label: string; color: string; }

const LEVEL_META: Record<PasswordLevel, PasswordLevelMeta> = {
  'weak': { label: '弱', color: '#ef4444' },
  'fair': { label: '一般', color: '#f59e0b' },
  'good': { label: '良好', color: '#3b82f6' },
  'strong': { label: '强', color: '#10b981' },
};

export function levelMeta(level: PasswordLevel): PasswordLevelMeta {
  return LEVEL_META[level];
}
