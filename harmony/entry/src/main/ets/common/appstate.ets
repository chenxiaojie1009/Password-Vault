/**
 * 全局应用状态 — 当前登录用户、服务器地址、TOFU 证书指纹
 * 通过 AppStorage 跨组件共享
 */
import * as storage from '../data/storage';
import type { StoredUser } from './types';

const KEY_USER = 'app_user';
const KEY_SERVER = 'app_server';
const KEY_TOKEN = 'app_token';
const KEY_READY = 'app_ready';

/** 初始化全局状态（从本地恢复） */
export async function initAppState(): Promise<void> {
  const user = await storage.getStoredUser();
  const token = await storage.getToken();
  const server = await storage.getServerUrl();
  AppStorage.setOrCreate<StoredUser | null>(KEY_USER, user);
  AppStorage.setOrCreate<string>(KEY_TOKEN, token);
  AppStorage.setOrCreate<string>(KEY_SERVER, server);
  AppStorage.setOrCreate<boolean>(KEY_READY, true);
}

/** 设置当前用户 */
export function setCurrentUser(user: StoredUser | null): void {
  AppStorage.setOrCreate<StoredUser | null>(KEY_USER, user);
}

/** 取当前用户 */
export function getCurrentUser(): StoredUser | null {
  return AppStorage.get<StoredUser | null>(KEY_USER) ?? null;
}

/** 设置 token */
export function setToken(token: string): void {
  AppStorage.setOrCreate<string>(KEY_TOKEN, token);
}

/** 取 token */
export function getToken(): string {
  return AppStorage.get<string>(KEY_TOKEN) ?? '';
}

/** 设置服务器 */
export function setServerState(server: string): void {
  AppStorage.setOrCreate<string>(KEY_SERVER, server);
}

/** 取服务器 */
export function getServerState(): string {
  return AppStorage.get<string>(KEY_SERVER) ?? '';
}

/** 是否已就绪 */
export function isReady(): boolean {
  return AppStorage.get<boolean>(KEY_READY) ?? false;
}

/** 是否已登录 */
export function isAuthed(): boolean {
  const u = getCurrentUser();
  const t = getToken();
  return u !== null && t.length > 0;
}

/** 退出登录 */
export async function logoutState(): Promise<void> {
  await storage.logout();
  setCurrentUser(null);
  setToken('');
}

export { KEY_USER, KEY_SERVER, KEY_TOKEN, KEY_READY };
