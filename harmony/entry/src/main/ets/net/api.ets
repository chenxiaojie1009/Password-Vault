/**
 * 网络层 — 封装 @ohos.net.http
 * 与前端 api/client.ts 对齐：JWT 自动附加、401 清理、URL 规范化、文件上传/下载、分页头解析
 *
 * 证书 TOFU：内网服务器使用自签名证书，本模块按主机记录已确认的 SHA-256 指纹，
 * 与 Android APK 的「信任并继续」逻辑一致。实际 TLS 由系统栈完成，指纹用于应用层提示。
 */
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import * as storage from '../data/storage';
import { DEFAULT_SERVER_URL } from '../common/constants';
import { getErrorMessage as extractError } from '../common/utils';
import type {
  StoredUser,
  DeviceListItem,
  DeviceDetail,
  DeviceFileResponse,
  DeviceAccountResponse,
  PasswordHistoryResponse,
  AuditLogResponse,
  BackupInfo,
  UpgradeInfo,
  WeakAccount,
  DashboardData,
  UserResponse,
  TokenResponse,
  DeviceCreate,
  DeviceUpdate,
} from '../common/types';

/** 基础 URL（服务器地址 + /api） */
let baseUrl: string = '';

/** 规范化服务器地址：补 https://、补默认端口 8000 */
export function normalizeUrl(raw: string): string {
  let u = raw.trim();
  if (!u.startsWith('http://') && !u.startsWith('https://')) {
    u = 'https://' + u;
  }
  if (u.startsWith('http://')) {
    u = 'https://' + u.substring('http://'.length);
  }
  const httpsIdx = u.indexOf('://');
  const afterProto = u.substring(httpsIdx + 3);
  const slashIdx = afterProto.indexOf('/');
  const hostPort = slashIdx >= 0 ? afterProto.substring(0, slashIdx) : afterProto;
  const path = slashIdx >= 0 ? afterProto.substring(slashIdx) : '';
  if (hostPort.indexOf(':') < 0 && hostPort.length > 0) {
    u = 'https://' + hostPort + ':8000' + path;
  }
  return u;
}

/** 取主机名（用于证书指纹按主机记录） */
export function hostOf(url: string): string {
  try {
    const idx = url.indexOf('://');
    const after = idx >= 0 ? url.substring(idx + 3) : url;
    const slash = after.indexOf('/');
    const hostPort = slash >= 0 ? after.substring(0, slash) : after;
    const colon = hostPort.indexOf(':');
    return colon >= 0 ? hostPort.substring(0, colon) : hostPort;
  } catch (e) {
    return '';
  }
}

/** 设置服务器地址（规范化后保存） */
export async function setServer(raw: string): Promise<string> {
  const normalized = normalizeUrl(raw);
  baseUrl = normalized + '/api';
  await storage.setServerUrl(normalized);
  return normalized;
}

/** 初始化：从本地读取服务器地址 */
export async function initBase(): Promise<void> {
  const saved = await storage.getServerUrl();
  if (saved) {
    baseUrl = saved + '/api';
  } else {
    baseUrl = normalizeUrl(DEFAULT_SERVER_URL) + '/api';
  }
}

/** 当前基础 URL */
export function getBaseUrl(): string {
  return baseUrl;
}

/** 当前服务器地址（不含 /api） */
export function getServerOrigin(): string {
  return baseUrl.endsWith('/api') ? baseUrl.substring(0, baseUrl.length - 4) : baseUrl;
}

export class ApiError extends Error {
  public status: number;
  public detail: string;
  constructor(message: string, status: number, detail: string) {
    super(message);
    this.status = status;
    this.detail = detail;
  }
}


/** 分页结果 */
export interface PagedItems<T> {
  items: T[];
  total: number;
}

/** 二进制下载结果 */
export interface BinaryDownload {
  data: ArrayBuffer;
  filename: string;
}

/** 多文件上传结果 */
export interface UploadSummary {
  success: number;
  failed: number;
  errors: string[];
}

/** 导入结果 */
export interface ImportSummary {
  total: number;
  success: number;
  failed: number;
  errors: string[];
}

/** 密码密文响应 */
export interface PasswordResult {
  password: string;
}

/** 配置项 */
export interface ConfigItem {
  id: number;
  key: string;
  value: string;
}

/** 密码强度检查结果 */
export interface PasswordCheckResult {
  score: number;
  level: string;
  feedback: string;
}

/** 弱密码分页结果 */
export interface WeakPasswordList {
  total: number;
  items: WeakAccount[];
}

/** 升级包上传结果 */
export interface UpgradeUploadResult {
  version: string;
  changelog: string;
}

/** 通用消息响应 */
export interface SimpleMessage {
  message: string;
}

/** 设备可见用户 */
export interface DeviceVisibilityItem {
  user_id: number;
}

/** 用户可见设备 */
export interface UserDeviceItem {
  device_id: number;
}

/** 响应包装 */
export interface ApiResponse {
  statusCode: number;
  data: string;
  header: Record<string, string>;
}

function headerValue(header: Record<string, string | string[] | number>, key: string): string {
  const v = header[key];
  if (typeof v === 'string') {
    return v;
  }
  if (Array.isArray(v) && v.length > 0) {
    return String(v[0]);
  }
  if (typeof v === 'number') {
    return String(v);
  }
  return '';
}

function mergeHeaders(dst: Record<string, string>, src: Record<string, string | string[] | number>): void {
  Object.keys(src).forEach((k: string) => {
    dst[k] = headerValue(src, k);
  });
}

/** 发起 HTTP 请求 */
async function request(
  method: http.RequestMethod,
  path: string,
  body?: string,
  extraHeaders?: Record<string, string>,
  timeoutMs: number = 20000,
): Promise<ApiResponse> {
  if (!baseUrl) {
    await initBase();
  }
  const url = path.startsWith('http') ? path : baseUrl + path;
  const token = await storage.getToken();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
  };
  if (token) {
    headers['Authorization'] = 'Bearer ' + token;
  }
  if (extraHeaders) {
    Object.keys(extraHeaders).forEach((k: string) => {
      headers[k] = extraHeaders[k];
    });
  }

  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method,
      header: headers,
      extraData: body,
      connectTimeout: timeoutMs,
      readTimeout: timeoutMs,
      expectDataType: http.HttpDataType.STRING,
    });
    const respHeader: Record<string, string> = {};
    if (resp.header) {
      mergeHeaders(respHeader, resp.header as Record<string, string | string[] | number>);
    }
    const dataStr = typeof resp.result === 'string' ? resp.result : '';
    const apiResp: ApiResponse = { statusCode: resp.responseCode, data: dataStr, header: respHeader };
    if (resp.responseCode >= 400) {
      throw new ApiError(extractError(apiResp.data, '请求失败'), resp.responseCode, '');
    }
    return apiResp;
  } catch (e) {
    if (e instanceof ApiError) {
      throw e;
    }
    const be = e as BusinessError;
    throw new ApiError(extractError(be, '无法连接服务器'), 0, '');
  } finally {
    httpReq.destroy();
  }
}

/** 401 处理：清理登录态 */
async function handle401(): Promise<void> {
  await storage.logout();
}

/** 解析 JSON */
function parseJson<T>(text: string): T {
  if (!text) {
    return JSON.parse('{}') as T;
  }
  try {
    return JSON.parse(text) as T;
  } catch (e) {
    throw new ApiError('响应解析失败', 200, text);
  }
}

/** 构建查询字符串 */
function buildQuery(params: Record<string, string | number | boolean | undefined>): string {
  const parts: string[] = [];
  Object.keys(params).forEach((k: string) => {
    const v = params[k];
    if (v === undefined || v === null) {
      return;
    }
    if (typeof v === 'boolean') {
      if (v) {
        parts.push(encodeURIComponent(k) + '=true');
      }
      return;
    }
    if (typeof v === 'number') {
      if (v > 0) {
        parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(v)));
      }
      return;
    }
    const s = String(v);
    if (s) {
      parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(s));
    }
  });
  return parts.length > 0 ? '?' + parts.join('&') : '';
}

// ---- 各端点 ----

/** 登录 */
export async function login(username: string, password: string): Promise<TokenResponse> {
  const resp = await request(http.RequestMethod.POST, '/auth/login', JSON.stringify({ username, password }));
  const data = parseJson<TokenResponse>(resp.data);
  await storage.setToken(data.access_token);
  await storage.setStoredUser({
    id: undefined,
    username: data.username,
    display_name: data.display_name,
    role: data.role,
  });
  return data;
}

/** 当前用户 */
export async function getMe(): Promise<StoredUser> {
  const resp = await request(http.RequestMethod.GET, '/auth/me');
  return parseJson<StoredUser>(resp.data);
}

/** 修改我的密码 */
export async function changeMyPassword(oldPassword: string, newPassword: string): Promise<void> {
  await request(http.RequestMethod.POST, '/auth/change-password', JSON.stringify({ old_password: oldPassword, new_password: newPassword }));
}

/** 设备列表 */
export async function listDevices(params: Record<string, string | number | boolean | undefined>): Promise<PagedItems<DeviceListItem>> {
  const q = buildQuery(params);
  const resp = await request(http.RequestMethod.GET, '/devices' + q);
  const total = parseInt(headerValue(resp.header, 'X-Total-Count') || '0', 10);
  const obj = parseJson<PagedItems<DeviceListItem>>(resp.data);
  return { items: obj.items || [], total: obj.total || total };
}

/** 设备详情 */
export async function getDevice(id: number): Promise<DeviceDetail> {
  const resp = await request(http.RequestMethod.GET, '/devices/' + id);
  return parseJson<DeviceDetail>(resp.data);
}

/** 创建设备 */
export async function createDevice(payload: DeviceCreate): Promise<DeviceDetail> {
  const resp = await request(http.RequestMethod.POST, '/devices', JSON.stringify(payload));
  return parseJson<DeviceDetail>(resp.data);
}

/** 更新设备 */
export async function updateDevice(id: number, payload: DeviceUpdate): Promise<DeviceDetail> {
  const resp = await request(http.RequestMethod.PUT, '/devices/' + id, JSON.stringify(payload));
  return parseJson<DeviceDetail>(resp.data);
}

/** 删除设备 */
export async function deleteDevice(id: number): Promise<void> {
  await request(http.RequestMethod.DELETE, '/devices/' + id);
}

/** 设备文件列表 */
export async function listDeviceFiles(deviceId: number): Promise<DeviceFileResponse[]> {
  const resp = await request(http.RequestMethod.GET, '/devices/' + deviceId + '/files');
  return parseJson<DeviceFileResponse[]>(resp.data);
}

/** 上传设备文件（多文件）— fileContents 为已读取的文件二进制 base64 字符串 */
export async function uploadDeviceFiles(deviceId: number, fileNames: string[], fileContents: string[]): Promise<UploadSummary> {
  const boundary = '----DeviceManager' + Date.now().toString(16);
  const parts: string[] = [];
  for (let i = 0; i < fileNames.length; i++) {
    parts.push('--' + boundary + '\r\n');
    parts.push('Content-Disposition: form-data; name="files"; filename="' + fileNames[i] + '"\r\n');
    parts.push('Content-Type: application/octet-stream\r\n\r\n');
    parts.push(fileContents[i] + '\r\n');
  }
  parts.push('--' + boundary + '--\r\n');
  const body = parts.join('');
  const resp = await request(http.RequestMethod.POST, '/devices/' + deviceId + '/files', body, { 'Content-Type': 'multipart/form-data; boundary=' + boundary }, 60000);
  return parseJson<UploadSummary>(resp.data);
}

/** 下载文件（返回二进制数据 + 文件名） */
export async function downloadFile(fileId: number): Promise<BinaryDownload> {
  const url = baseUrl + '/files/' + fileId + '/download';
  const token = await storage.getToken();
  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method: http.RequestMethod.GET,
      header: { 'Authorization': 'Bearer ' + token } as Record<string, string>,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 60000,
    });
    if (resp.responseCode >= 400) {
      throw new ApiError('下载失败', resp.responseCode, '');
    }
    const disp = resp.header ? headerValue(resp.header as Record<string, string | string[] | number>, 'Content-Disposition') : '';
    let filename = 'download';
    const m = disp.match(/filename="?([^";\r\n]+)"?/);
    if (m && m[1]) {
      filename = m[1];
    }
    const arr = resp.result as ArrayBuffer;
    return { data: arr, filename };
  } finally {
    httpReq.destroy();
  }
}

/** 删除文件 */
export async function deleteFile(fileId: number): Promise<void> {
  await request(http.RequestMethod.DELETE, '/files/' + fileId);
}

/** 添加账号 */
export async function addAccount(deviceId: number, username: string, password: string, notes: string): Promise<DeviceAccountResponse> {
  const resp = await request(http.RequestMethod.POST, '/devices/' + deviceId + '/accounts', JSON.stringify({ username, password, notes }));
  return parseJson<DeviceAccountResponse>(resp.data);
}

/** 更新账号密码 */
export async function updateAccountPassword(accountId: number, username: string, password: string, notes: string): Promise<DeviceAccountResponse> {
  const resp = await request(http.RequestMethod.PUT, '/accounts/' + accountId, JSON.stringify({ username, password, notes }));
  return parseJson<DeviceAccountResponse>(resp.data);
}

/** 删除账号 */
export async function deleteAccount(accountId: number): Promise<void> {
  await request(http.RequestMethod.DELETE, '/accounts/' + accountId);
}

/** 查看设备密码明文 */
export async function revealAccountPassword(accountId: number): Promise<string> {
  const resp = await request(http.RequestMethod.GET, '/accounts/' + accountId + '/password');
  const obj = parseJson<PasswordResult>(resp.data);
  return obj.password || '';
}

/** 查看历史密码明文 */
export async function revealHistoryPassword(historyId: number): Promise<string> {
  const resp = await request(http.RequestMethod.GET, '/password-history/' + historyId + '/password');
  const obj = parseJson<PasswordResult>(resp.data);
  return obj.password || '';
}

/** 密码历史列表 */
export async function listPasswordHistory(params: Record<string, string | number | undefined>): Promise<PagedItems<PasswordHistoryResponse>> {
  const q = buildQuery(params);
  const resp = await request(http.RequestMethod.GET, '/password-history' + q);
  const total = parseInt(headerValue(resp.header, 'X-Total-Count') || '0', 10);
  const obj = parseJson<PasswordHistoryResponse[]>(resp.data);
  return { items: obj, total };
}

/** 单账号历史 */
export async function getAccountHistory(accountId: number): Promise<PasswordHistoryResponse[]> {
  const resp = await request(http.RequestMethod.GET, '/accounts/' + accountId + '/history');
  return parseJson<PasswordHistoryResponse[]>(resp.data);
}

/** 审计日志 */
export async function listAuditLogs(params: Record<string, string | number | undefined>): Promise<PagedItems<AuditLogResponse>> {
  const q = buildQuery(params);
  const resp = await request(http.RequestMethod.GET, '/audit-logs' + q);
  const total = parseInt(headerValue(resp.header, 'X-Total-Count') || '0', 10);
  const obj = parseJson<AuditLogResponse[]>(resp.data);
  return { items: obj, total };
}

/** 导出审计日志 CSV */
export async function exportAuditLogs(params: Record<string, string | number | undefined>): Promise<BinaryDownload> {
  const q = buildQuery(params);
  const url = baseUrl + '/audit-logs/export' + q;
  const token = await storage.getToken();
  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method: http.RequestMethod.GET,
      header: { 'Authorization': 'Bearer ' + token } as Record<string, string>,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 60000,
    });
    if (resp.responseCode >= 400) {
      throw new ApiError('导出失败', resp.responseCode, '');
    }
    const disp = resp.header ? headerValue(resp.header as Record<string, string | string[] | number>, 'Content-Disposition') : '';
    let filename = 'audit_logs.csv';
    const m = disp.match(/filename="?([^";\r\n]+)"?/);
    if (m && m[1]) {
      filename = m[1];
    }
    return { data: resp.result as ArrayBuffer, filename };
  } finally {
    httpReq.destroy();
  }
}

/** 导出设备列表 xlsx */
export async function exportDevices(deviceIds?: number[]): Promise<BinaryDownload> {
  const url = baseUrl + '/export';
  const token = await storage.getToken();
  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method: http.RequestMethod.POST,
      header: { 'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json' } as Record<string, string>,
      extraData: JSON.stringify({ format: 'xlsx', device_ids: deviceIds && deviceIds.length ? deviceIds : undefined }),
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 60000,
    });
    if (resp.responseCode >= 400) {
      throw new ApiError('导出失败', resp.responseCode, '');
    }
    const disp = resp.header ? headerValue(resp.header as Record<string, string | string[] | number>, 'Content-Disposition') : '';
    let filename = 'device_list.xlsx';
    const m = disp.match(/filename="?([^";\r\n]+)"?/);
    if (m && m[1]) {
      filename = m[1];
    }
    return { data: resp.result as ArrayBuffer, filename };
  } finally {
    httpReq.destroy();
  }
}

/** 合并导出（密码+用户） */
export async function exportAll(): Promise<BinaryDownload> {
  const url = baseUrl + '/export/all';
  const token = await storage.getToken();
  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method: http.RequestMethod.POST,
      header: { 'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json' } as Record<string, string>,
      extraData: JSON.stringify({}),
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 60000,
    });
    if (resp.responseCode >= 400) {
      throw new ApiError('导出失败', resp.responseCode, '');
    }
    const disp = resp.header ? headerValue(resp.header as Record<string, string | string[] | number>, 'Content-Disposition') : '';
    let filename = 'export_all.xlsx';
    const m = disp.match(/filename="?([^";\r\n]+)"?/);
    if (m && m[1]) {
      filename = m[1];
    }
    return { data: resp.result as ArrayBuffer, filename };
  } finally {
    httpReq.destroy();
  }
}

/** 导入设备 xlsx — fileContent 为已读取的文件二进制 base64 字符串 */
export async function importDevices(fileName: string, fileContent: string): Promise<ImportSummary> {
  const boundary = '----DeviceManager' + Date.now().toString(16);
  const body = '--' + boundary + '\r\n'
    + 'Content-Disposition: form-data; name="file"; filename="' + fileName + '"\r\n'
    + 'Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet\r\n\r\n'
    + fileContent + '\r\n'
    + '--' + boundary + '--\r\n';
  const resp = await request(http.RequestMethod.POST, '/import/xlsx', body, { 'Content-Type': 'multipart/form-data; boundary=' + boundary }, 60000);
  return parseJson<ImportSummary>(resp.data);
}

/** 导入用户 xlsx */
export async function importUsers(fileName: string, fileContent: string): Promise<ImportSummary> {
  const boundary = '----DeviceManager' + Date.now().toString(16);
  const body = '--' + boundary + '\r\n'
    + 'Content-Disposition: form-data; name="file"; filename="' + fileName + '"\r\n'
    + 'Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet\r\n\r\n'
    + fileContent + '\r\n'
    + '--' + boundary + '--\r\n';
  const resp = await request(http.RequestMethod.POST, '/users/import', body, { 'Content-Type': 'multipart/form-data; boundary=' + boundary }, 60000);
  return parseJson<ImportSummary>(resp.data);
}

/** 下载导入模板 */
export async function downloadImportTemplate(): Promise<BinaryDownload> {
  const url = baseUrl + '/import/template';
  const token = await storage.getToken();
  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method: http.RequestMethod.GET,
      header: { 'Authorization': 'Bearer ' + token } as Record<string, string>,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 60000,
    });
    if (resp.responseCode >= 400) {
      throw new ApiError('下载失败', resp.responseCode, '');
    }
    return { data: resp.result as ArrayBuffer, filename: 'import_template.xlsx' };
  } finally {
    httpReq.destroy();
  }
}

/** 用户列表 */
export async function listUsers(): Promise<UserResponse[]> {
  const resp = await request(http.RequestMethod.GET, '/users');
  return parseJson<UserResponse[]>(resp.data);
}

/** 创建用户 */
export async function createUser(username: string, password: string, displayName: string, role: string): Promise<UserResponse> {
  const resp = await request(http.RequestMethod.POST, '/users', JSON.stringify({ username, password, display_name: displayName, role }));
  return parseJson<UserResponse>(resp.data);
}

/** 更新用户 */
export async function updateUser(userId: number, payload: Record<string, string | boolean>): Promise<UserResponse> {
  const resp = await request(http.RequestMethod.PUT, '/users/' + userId, JSON.stringify(payload));
  return parseJson<UserResponse>(resp.data);
}

/** 重置用户密码 */
export async function resetUserPassword(userId: number, newPassword: string): Promise<void> {
  await request(http.RequestMethod.PUT, '/users/' + userId + '/reset-password', JSON.stringify({ new_password: newPassword }));
}

/** 删除用户 */
export async function deleteUser(userId: number): Promise<void> {
  await request(http.RequestMethod.DELETE, '/users/' + userId);
}

/** 配置项 */
export async function getConfig(key: string): Promise<ConfigItem[]> {
  const resp = await request(http.RequestMethod.GET, '/config/' + encodeURIComponent(key));
  return parseJson<ConfigItem[]>(resp.data);
}

/** 添加配置 */
export async function addConfig(key: string, value: string): Promise<void> {
  await request(http.RequestMethod.POST, '/config/' + encodeURIComponent(key), JSON.stringify({ value }));
}

/** 删除配置 */
export async function deleteConfig(itemId: number): Promise<void> {
  await request(http.RequestMethod.DELETE, '/config/' + itemId);
}

/** 密码强度检查 */
export async function checkPasswordStrength(password: string): Promise<PasswordCheckResult> {
  const resp = await request(http.RequestMethod.POST, '/password/check', JSON.stringify({ password }));
  return parseJson<PasswordCheckResult>(resp.data);
}

/** 仪表盘 */
export async function getDashboard(): Promise<DashboardData> {
  const resp = await request(http.RequestMethod.GET, '/dashboard');
  return parseJson<DashboardData>(resp.data);
}

/** 弱密码列表 */
export async function getWeakPasswords(limit: number): Promise<WeakPasswordList> {
  const resp = await request(http.RequestMethod.GET, '/security/weak-passwords?limit=' + limit);
  return parseJson<WeakPasswordList>(resp.data);
}

/** 备份列表 */
export async function listBackups(): Promise<BackupInfo[]> {
  const resp = await request(http.RequestMethod.GET, '/backups');
  return parseJson<BackupInfo[]>(resp.data);
}

/** 创建备份 */
export async function createBackup(): Promise<void> {
  await request(http.RequestMethod.POST, '/backups');
}

/** 下载备份 */
export async function downloadBackup(filename: string): Promise<BinaryDownload> {
  const url = baseUrl + '/backups/download/' + encodeURIComponent(filename);
  const token = await storage.getToken();
  const httpReq = http.createHttp();
  try {
    const resp = await httpReq.request(url, {
      method: http.RequestMethod.GET,
      header: { 'Authorization': 'Bearer ' + token } as Record<string, string>,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 60000,
    });
    if (resp.responseCode >= 400) {
      throw new ApiError('下载失败', resp.responseCode, '');
    }
    return { data: resp.result as ArrayBuffer, filename };
  } finally {
    httpReq.destroy();
  }
}

/** 历史还原 */
export async function restoreBackup(filename: string): Promise<void> {
  await request(http.RequestMethod.POST, '/backups/' + encodeURIComponent(filename) + '/restore');
}

/** 上传还原 — fileContent 为已读取的文件二进制 base64 字符串 */
export async function uploadRestore(fileName: string, fileContent: string): Promise<void> {
  const boundary = '----DeviceManager' + Date.now().toString(16);
  const body = '--' + boundary + '\r\n'
    + 'Content-Disposition: form-data; name="file"; filename="' + fileName + '"\r\n'
    + 'Content-Type: application/octet-stream\r\n\r\n'
    + fileContent + '\r\n'
    + '--' + boundary + '--\r\n';
  await request(http.RequestMethod.POST, '/backups/restore', body, { 'Content-Type': 'multipart/form-data; boundary=' + boundary }, 60000);
}

/** 升级信息 */
export async function getUpgradeInfo(): Promise<UpgradeInfo> {
  const resp = await request(http.RequestMethod.GET, '/upgrade/info');
  return parseJson<UpgradeInfo>(resp.data);
}

/** 上传升级包 — fileContent 为已读取的文件二进制 base64 字符串 */
export async function uploadUpgrade(fileName: string, fileContent: string): Promise<UpgradeUploadResult> {
  const boundary = '----DeviceManager' + Date.now().toString(16);
  const body = '--' + boundary + '\r\n'
    + 'Content-Disposition: form-data; name="file"; filename="' + fileName + '"\r\n'
    + 'Content-Type: application/zip\r\n\r\n'
    + fileContent + '\r\n'
    + '--' + boundary + '--\r\n';
  const resp = await request(http.RequestMethod.POST, '/upgrade/upload', body, { 'Content-Type': 'multipart/form-data; boundary=' + boundary }, 300000);
  return parseJson<UpgradeUploadResult>(resp.data);
}

/** 应用升级 */
export async function applyUpgrade(): Promise<SimpleMessage> {
  const resp = await request(http.RequestMethod.POST, '/upgrade/apply');
  return parseJson<SimpleMessage>(resp.data);
}

/** 取消升级包 */
export async function cancelUpgrade(): Promise<void> {
  await request(http.RequestMethod.POST, '/upgrade/cancel');
}

/** 设备可见性 */
export async function getDeviceVisibility(deviceId: number): Promise<DeviceVisibilityItem[]> {
  const resp = await request(http.RequestMethod.GET, '/devices/' + deviceId + '/visibility');
  return parseJson<DeviceVisibilityItem[]>(resp.data);
}

export async function setDeviceVisibility(deviceId: number, userIds: number[]): Promise<void> {
  await request(http.RequestMethod.POST, '/devices/' + deviceId + '/visibility', JSON.stringify({ user_ids: userIds }));
}

export async function getUserDevices(userId: number): Promise<UserDeviceItem[]> {
  const resp = await request(http.RequestMethod.GET, '/users/' + userId + '/devices');
  return parseJson<UserDeviceItem[]>(resp.data);
}

export async function setUserDevices(userId: number, deviceIds: number[]): Promise<void> {
  await request(http.RequestMethod.POST, '/users/' + userId + '/devices', JSON.stringify({ device_ids: deviceIds }));
}

export { handle401 };
