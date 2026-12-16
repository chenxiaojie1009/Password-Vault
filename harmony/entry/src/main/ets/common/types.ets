/**
 * 全局类型定义 — 与后端 schemas.py / models.py 保持一致
 */

/** 角色 */
export type Role = 'admin' | 'operator' | 'editor' | 'viewer';

/** 登录响应 */
export interface TokenResponse {
  access_token: string;
  token_type: string;
  username: string;
  display_name: string;
  role: Role;
  must_change_password: boolean;
}

/** 当前登录用户（本地缓存） */
export interface StoredUser {
  id?: number;
  username: string;
  display_name?: string;
  role: Role;
}

/** 用户响应 */
export interface UserResponse {
  id: number;
  username: string;
  display_name: string;
  role: string;
  is_active: boolean;
  must_change_password: boolean;
  created_at: string;
}

/** IP 地址 */
export interface IPResponse {
  id: number;
  address: string;
  label: string;
}

/** MAC 地址 */
export interface MACResponse {
  id: number;
  address: string;
  label: string;
}

/** 设备账号 */
export interface DeviceAccountResponse {
  id: number;
  username: string;
  notes: string;
  updated_at?: string;
}

/** 设备列表项 */
export interface DeviceListItem {
  id: number;
  name: string;
  device_type: string;
  ip_address: string;
  mac_address: string;
  account_count: number;
  is_network_involved: boolean;
  device_level: string;
  updated_at: string;
  location?: string;
}

/** 设备详情 */
export interface DeviceDetail {
  id: number;
  name: string;
  device_type: string;
  location: string;
  notes: string;
  is_network_involved: boolean;
  device_level: string;
  created_at: string;
  updated_at: string;
  ips: IPResponse[];
  macs: MACResponse[];
  accounts: DeviceAccountResponse[];
}

/** 设备文件 */
export interface DeviceFileResponse {
  id: number;
  device_id: number;
  original_filename: string;
  file_size: number;
  file_type: string;
  upload_by_name: string;
  created_at: string;
}

/** 密码历史 */
export interface PasswordHistoryResponse {
  id: number;
  account_id: number;
  changed_by: number;
  changed_by_name: string;
  changed_at: string;
  reason: string;
  account_name: string;
  device_name: string;
}

/** 审计日志 */
export interface AuditLogResponse {
  id: number;
  username: string;
  action: string;
  target_type: string;
  target_id: number | null;
  detail: string;
  ip_address: string;
  created_at: string;
}

/** 备份信息 */
export interface BackupInfo {
  filename: string;
  size_bytes: number;
  created_at: string;
}

/** 升级信息 */
export interface UpgradeStagedInfo {
  version: string;
  changelog: string;
  size_bytes: number;
  uploaded_at: string;
}

export interface UpgradeInfo {
  current_version: string;
  frozen: boolean;
  base_dir: string;
  applying: boolean;
  staged: UpgradeStagedInfo | null;
}

/** 弱密码账户 */
export interface WeakAccount {
  device_id: number;
  device_name: string;
  account_id: number;
  account_name: string;
  score: number;
  level: string;
  feedback: string;
  updated_at: string;
}

export interface WeakPasswordResult {
  total: number;
  items: WeakAccount[];
}

/** 密码强度 */
export type PasswordLevel = 'weak' | 'fair' | 'good' | 'strong';

export interface PasswordStrength {
  score: number;
  level: PasswordLevel;
  label: string;
  color: string;
  feedback: string;
}

/** 仪表盘数据 */
export interface DashboardData {
  device_count: number;
  account_count: number;
  user_count: number;
  today_logs: number;
  network_device_count: number;
  weak_password_count: number;
  type_stats: Record<string, number>;
  weekly_logs: number[];
  recent_logs: RecentLog[];
}

export interface RecentLog {
  id: number;
  username: string;
  action: string;
  target_type: string;
  detail: string;
  created_at: string;
}

/** 分页结果 */
export interface PageResult<T> {
  items: T[];
  total: number;
}

/** 设备创建/更新载荷 */
export interface IPCreate { address: string; label: string; }
export interface MACCreate { address: string; label: string; }
export interface DeviceAccountCreate { username: string; password: string; notes: string; }

export interface DeviceCreate {
  name: string;
  device_type: string;
  location: string;
  notes: string;
  is_network_involved: boolean;
  device_level: string;
  ips: IPCreate[];
  macs: MACCreate[];
  accounts: DeviceAccountCreate[];
}

export interface DeviceUpdate {
  name?: string;
  device_type?: string;
  location?: string;
  notes?: string;
  is_network_involved?: boolean;
  device_level?: string;
  ips?: IPCreate[];
  macs?: MACCreate[];
}
