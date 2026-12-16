/**
 * 密码强度评分 — 与后端 /api/password/check 的 5 维度算法保持一致
 */
import type { PasswordStrength, PasswordLevel } from './types';

interface PasswordLevelMeta {
  label: string;
  color: string;
}

const LEVEL_META: Record<PasswordLevel, PasswordLevelMeta> = {
  'weak': { label: '弱', color: '#ef4444' },
  'fair': { label: '一般', color: '#f59e0b' },
  'good': { label: '良好', color: '#3b82f6' },
  'strong': { label: '强', color: '#10b981' },
};

/**
 * 本地密码强度评分（5 维度：长度/小写/大写/数字/特殊字符）
 */
export function evaluatePasswordStrength(password: string): PasswordStrength {
  let score = 0;
  const parts: string[] = [];
  if (password.length >= 8) {
    score += 1;
  } else {
    parts.push('至少8位');
  }
  if (/[a-z]/.test(password)) {
    score += 1;
  } else {
    parts.push('需要小写字母');
  }
  if (/[A-Z]/.test(password)) {
    score += 1;
  } else {
    parts.push('需要大写字母');
  }
  if (/[0-9]/.test(password)) {
    score += 1;
  } else {
    parts.push('需要数字');
  }
  if (/[^a-zA-Z0-9]/.test(password)) {
    score += 1;
  } else {
    parts.push('建议特殊字符');
  }

  const level: PasswordLevel = score <= 1 ? 'weak' : score === 2 ? 'fair' : score === 3 ? 'good' : 'strong';
  return {
    score,
    level,
    label: LEVEL_META[level].label,
    color: LEVEL_META[level].color,
    feedback: score < 4 ? parts.join('；') : '密码强度良好',
  };
}
