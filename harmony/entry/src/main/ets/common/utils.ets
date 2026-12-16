/**
 * 通用工具函数 — 与前端 utils.ts 保持一致
 */
import { evaluatePasswordStrength } from './password';
import type { PasswordStrength } from './types';
import { SECRET_AUTO_HIDE_MS } from './constants';
import { pasteboard } from '@kit.BasicServicesKit';

/** 复制文本到剪贴板 */
export async function copyText(text: string): Promise<boolean> {
  if (!text) {
    return false;
  }
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    const systemPasteboard = pasteboard.getSystemPasteboard();
    await systemPasteboard.setData(data);
    return true;
  } catch (e) {
    return false;
  }
}

/** 生成强随机密码（含大小写/数字/特殊字符） */
export function generatePassword(length: number = 16): string {
  const lower = 'abcdefghijklmnopqrstuvwxyz';
  const upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  const digits = '0123456789';
  const symbols = '!@#$%^&*()-_=+[]{};:,.<>?';
  const all = lower + upper + digits + symbols;
  const rand = (max: number): number => Math.floor(Math.random() * max);
  const chars: string[] = [
    lower.charAt(rand(lower.length)),
    upper.charAt(rand(upper.length)),
    digits.charAt(rand(digits.length)),
    symbols.charAt(rand(symbols.length)),
  ];
  for (let i = 4; i < Math.max(8, length); i++) {
    chars.push(all.charAt(rand(all.length)));
  }
  // Fisher-Yates 洗牌
  for (let i = chars.length - 1; i > 0; i--) {
    const j = rand(i + 1);
    const tmp = chars[i];
    chars[i] = chars[j];
    chars[j] = tmp;
  }
  return chars.join('');
}

/** 格式化文件大小 */
export function formatSize(bytes: number): string {
  if (bytes < 1024) {
    return bytes + ' B';
  }
  if (bytes < 1024 * 1024) {
    return (bytes / 1024).toFixed(1) + ' KB';
  }
  return (bytes / (1024 * 1024)).toFixed(2) + ' MB';
}

/** 格式化时间戳（北京时间，无时区后缀） */
export function formatDateTime(value?: string | null, withSeconds: boolean = false): string {
  if (!value) {
    return '-';
  }
  const d = new Date(value);
  if (isNaN(d.getTime())) {
    return '-';
  }
  const pad = (n: number): string => n < 10 ? '0' + n : '' + n;
  const y = d.getFullYear();
  const mo = pad(d.getMonth() + 1);
  const da = pad(d.getDate());
  const h = pad(d.getHours());
  const mi = pad(d.getMinutes());
  if (withSeconds) {
    const s = pad(d.getSeconds());
    return `${y}-${mo}-${da} ${h}:${mi}:${s}`;
  }
  return `${y}-${mo}-${da} ${h}:${mi}`;
}

/** 相对时间：刚刚 / n 分钟前 / n 小时前 / 日期 */
export function relativeTime(value?: string | null): string {
  if (!value) {
    return '-';
  }
  const t = new Date(value);
  if (isNaN(t.getTime())) {
    return '-';
  }
  const diff = Math.floor((Date.now() - t.getTime()) / 60000);
  if (diff < 0) {
    return `${t.getMonth() + 1}-${t.getDate()} ${pad2(t.getHours())}:${pad2(t.getMinutes())}`;
  }
  if (diff < 1) {
    return '刚刚';
  }
  if (diff < 60) {
    return `${diff} 分钟前`;
  }
  if (diff < 60 * 24) {
    return `${Math.floor(diff / 60)} 小时前`;
  }
  if (diff < 60 * 24 * 7) {
    return `${Math.floor(diff / (60 * 24))} 天前`;
  }
  return `${t.getMonth() + 1}-${t.getDate()} ${pad2(t.getHours())}:${pad2(t.getMinutes())}`;
}

function pad2(n: number): string {
  return n < 10 ? '0' + n : '' + n;
}

/** 从错误中提取可读提示 */
export function getErrorMessage(err: Error | string | null | undefined, fallback: string = '操作失败，请稍后重试'): string {
  if (err === undefined || err === null) {
    return fallback;
  }
  if (typeof err === 'string') {
    const s = err.trim();
    return s.length > 0 ? s : fallback;
  }
  const msg = err.message;
  if (typeof msg === 'string' && msg.length > 0 && msg !== 'undefined') {
    return msg;
  }
  return fallback;
}

/** 本地密码强度评分（与后端 5 维度算法一致） */
export function evaluatePasswordStrengthLocal(password: string): PasswordStrength {
  return evaluatePasswordStrength(password);
}

/** 密码自动隐藏时间（毫秒） */
export function secretAutoHideMs(): number {
  return SECRET_AUTO_HIDE_MS;
}

/** 判断字符串是否为空 */
export function isEmpty(s?: string | null): boolean {
  return s === undefined || s === null || s.trim() === '';
}

/** 取文件名扩展名（小写，含点） */
export function fileExtension(filename: string): string {
  const idx = filename.lastIndexOf('.');
  if (idx < 0) {
    return '';
  }
  return filename.slice(idx).toLowerCase();
}

/** 从路径/URI 取基础文件名 */
export function baseName(path: string): string {
  const idx = path.lastIndexOf('/');
  if (idx < 0) {
    return path;
  }
  return path.slice(idx + 1);
}
