/**
 * 本地持久化 — 使用 @ohos.data.preferences 保存服务器地址、登录态、证书指纹
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import type { StoredUser } from '../common/types';

const PREFS_NAME = 'device_manager_prefs';
const KEY_SERVER_URL = 'server_url';
const KEY_TOKEN = 'token';
const KEY_USER = 'user';
const KEY_REMEMBERED = 'remembered_username';
const KEY_TRUSTED_CERT_PREFIX = 'trusted_cert_';

let prefs: preferences.Preferences | null = null;

/** 初始化（在 EntryAbility 中调用一次） */
export async function initStorage(context: common.UIAbilityContext): Promise<void> {
  prefs = await preferences.getPreferences(context, PREFS_NAME);
}

function ensure(): preferences.Preferences {
  if (prefs === null) {
    throw new Error('存储未初始化');
  }
  return prefs;
}

/** 服务器地址 */
export async function getServerUrl(): Promise<string> {
  const v = await ensure().get(KEY_SERVER_URL, '');
  return typeof v === 'string' ? v : '';
}

export async function setServerUrl(url: string): Promise<void> {
  await ensure().put(KEY_SERVER_URL, url);
  await ensure().flush();
}

/** 登录 token */
export async function getToken(): Promise<string> {
  const v = await ensure().get(KEY_TOKEN, '');
  return typeof v === 'string' ? v : '';
}

export async function setToken(token: string): Promise<void> {
  await ensure().put(KEY_TOKEN, token);
  await ensure().flush();
}

export async function clearToken(): Promise<void> {
  await ensure().delete(KEY_TOKEN);
  await ensure().flush();
}

/** 当前用户 */
export async function getStoredUser(): Promise<StoredUser | null> {
  const v = await ensure().get(KEY_USER, '');
  if (typeof v !== 'string' || !v) {
    return null;
  }
  try {
    const obj: StoredUser = JSON.parse(v) as StoredUser;
    return obj;
  } catch (e) {
    return null;
  }
}

export async function setStoredUser(user: StoredUser): Promise<void> {
  await ensure().put(KEY_USER, JSON.stringify(user));
  await ensure().flush();
}

export async function clearStoredUser(): Promise<void> {
  await ensure().delete(KEY_USER);
  await ensure().flush();
}

/** 记住的用户名 */
export async function getRememberedUsername(): Promise<string> {
  const v = await ensure().get(KEY_REMEMBERED, '');
  return typeof v === 'string' ? v : '';
}

export async function setRememberedUsername(username: string): Promise<void> {
  await ensure().put(KEY_REMEMBERED, username);
  await ensure().flush();
}

export async function clearRememberedUsername(): Promise<void> {
  await ensure().delete(KEY_REMEMBERED);
  await ensure().flush();
}

/** 证书指纹（TOFU，按主机记住） */
export function trustedCertKey(host: string): string {
  return KEY_TRUSTED_CERT_PREFIX + host;
}

export async function getTrustedCert(host: string): Promise<string> {
  const v = await ensure().get(trustedCertKey(host), '');
  return typeof v === 'string' ? v : '';
}

export async function setTrustedCert(host: string, fingerprint: string): Promise<void> {
  await ensure().put(trustedCertKey(host), fingerprint);
  await ensure().flush();
}

/** 退出登录：清理 token 与用户 */
export async function logout(): Promise<void> {
  await clearToken();
  await clearStoredUser();
}
