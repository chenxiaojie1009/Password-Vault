/**
 * 通用工具函数
 */
import dayjs from 'dayjs';

/** 本地缓存的登录用户信息 */
export interface StoredUser {
  id?: number;
  username: string;
  display_name?: string;
  role: string;
}

/** 读取当前登录用户（localStorage 可能被手动改写，做一次容错） */
export function getStoredUser(): StoredUser {
  try {
    const user = JSON.parse(localStorage.getItem('user') || '{}');
    return {
      id: typeof user.id === 'number' ? user.id : undefined,
      username: String(user.username || ''),
      display_name: user.display_name ? String(user.display_name) : '',
      role: String(user.role || 'viewer'),
    };
  } catch {
    return { username: '', role: 'viewer' };
  }
}

/** 复制文本到剪贴板（兼容非安全上下文，如局域网 HTTP 访问） */
export async function copyText(text: string): Promise<boolean> {
  if (!text) return false;
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch {
    /* 继续走降级方案 */
  }
  try {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.top = '-9999px';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand('copy');
    document.body.removeChild(ta);
    return ok;
  } catch {
    return false;
  }
}

/** 生成强随机密码（crypto.getRandomValues，含大小写/数字/特殊字符） */
export function generatePassword(length = 16): string {
  const lower = 'abcdefghijklmnopqrstuvwxyz';
  const upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  const digits = '0123456789';
  const symbols = '!@#$%^&*()-_=+[]{};:,.<>?';
  const all = lower + upper + digits + symbols;

  const rand = (max: number): number => {
    const arr = new Uint32Array(1);
    crypto.getRandomValues(arr);
    return arr[0] % max;
  };

  // 确保每类字符至少出现一次
  const chars = [
    lower[rand(lower.length)],
    upper[rand(upper.length)],
    digits[rand(digits.length)],
    symbols[rand(symbols.length)],
  ];
  for (let i = 4; i < Math.max(8, length); i++) {
    chars.push(all[rand(all.length)]);
  }
  // Fisher-Yates 洗牌
  for (let i = chars.length - 1; i > 0; i--) {
    const j = rand(i + 1);
    [chars[i], chars[j]] = [chars[j], chars[i]];
  }
  return chars.join('');
}

/** 格式化文件大小 */
export function formatSize(bytes: number): string {
  if (bytes < 1024) return bytes + ' B';
  if (bytes < 1024 * 1024) return (bytes / 1024).toFixed(1) + ' KB';
  return (bytes / (1024 * 1024)).toFixed(2) + ' MB';
}

/** 格式化时间戳（后端返回北京时间，无时区后缀） */
export function formatDateTime(value?: string | null, withSeconds = false): string {
  if (!value) return '-';
  const d = dayjs(value);
  if (!d.isValid()) return '-';
  return d.format(withSeconds ? 'YYYY-MM-DD HH:mm:ss' : 'YYYY-MM-DD HH:mm');
}

/** 相对时间：刚刚 / n 分钟前 / n 小时前 / 日期 */
export function relativeTime(value?: string | null): string {
  if (!value) return '-';
  const t = dayjs(value);
  if (!t.isValid()) return '-';
  const diff = dayjs().diff(t, 'minute');
  if (diff < 0) return t.format('MM-DD HH:mm');
  if (diff < 1) return '刚刚';
  if (diff < 60) return `${diff} 分钟前`;
  if (diff < 60 * 24) return `${Math.floor(diff / 60)} 小时前`;
  if (diff < 60 * 24 * 7) return `${Math.floor(diff / (60 * 24))} 天前`;
  return t.format('MM-DD HH:mm');
}

/** 从 Axios 错误中提取可读提示 */
export function getErrorMessage(err: unknown, fallback = '操作失败，请稍后重试'): string {
  const e = err as {
    response?: { data?: { detail?: unknown } };
    code?: string;
    message?: string;
  };
  const detail = e?.response?.data?.detail;
  if (typeof detail === 'string' && detail) return detail;
  if (Array.isArray(detail) && detail.length) {
    const first = detail[0] as { msg?: string };
    if (first?.msg) return first.msg;
  }
  if (e?.code === 'ECONNABORTED') return '请求超时，请检查网络或服务器状态';
  if (e?.message === 'Network Error') return '无法连接服务器，请确认服务已启动';
  return fallback;
}

/** 触发浏览器下载 */
export function downloadBlob(data: BlobPart, filename: string, type?: string): void {
  const blob = data instanceof Blob ? data : new Blob([data], type ? { type } : undefined);
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  a.click();
  // 延迟释放，避免部分浏览器下载尚未开始就被回收
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export type PasswordLevel = 'weak' | 'fair' | 'good' | 'strong';

export interface PasswordStrength {
  score: number;
  level: PasswordLevel;
  label: string;
  color: string;
  feedback: string;
}

const LEVEL_META: Record<PasswordLevel, { label: string; color: string }> = {
  weak: { label: '弱', color: '#ef4444' },
  fair: { label: '一般', color: '#f59e0b' },
  good: { label: '良好', color: '#3b82f6' },
  strong: { label: '强', color: '#10b981' },
};

/**
 * 本地密码强度评分（与后端 /api/password/check 的 5 维度算法保持一致）。
 * 放在前端计算可以避免每敲一个字符就请求一次接口。
 */
export function evaluatePasswordStrength(password: string): PasswordStrength {
  let score = 0;
  const parts: string[] = [];
  if (password.length >= 8) score += 1;
  else parts.push('至少8位');
  if (/[a-z]/.test(password)) score += 1;
  else parts.push('需要小写字母');
  if (/[A-Z]/.test(password)) score += 1;
  else parts.push('需要大写字母');
  if (/[0-9]/.test(password)) score += 1;
  else parts.push('需要数字');
  if (/[^a-zA-Z0-9]/.test(password)) score += 1;
  else parts.push('建议特殊字符');

  const level: PasswordLevel = score <= 1 ? 'weak' : score === 2 ? 'fair' : score === 3 ? 'good' : 'strong';
  return {
    score,
    level,
    label: LEVEL_META[level].label,
    color: LEVEL_META[level].color,
    feedback: score < 4 ? parts.join('；') : '密码强度良好',
  };
}