import { useState, useEffect, useCallback, useMemo, useRef } from 'react';
import { Modal, Descriptions, Table, Tag, Typography, Button, Space, message, Avatar, Skeleton, Spin, Grid } from 'antd';
import {
  EyeOutlined, EditOutlined, EyeInvisibleOutlined, DownloadOutlined, CopyOutlined,
  FileOutlined, GlobalOutlined, HddOutlined, PaperClipOutlined, UserOutlined,
} from '@ant-design/icons';
import { useNavigate } from 'react-router-dom';
import api from '../api/client';
import { copyText, downloadBlob, evaluatePasswordStrength, formatDateTime, formatSize, getErrorMessage, getStoredUser } from '../utils';
import { TYPE_COLORS, LEVEL_COLORS, canEditDevice, canRevealSecrets } from '../constants';
import { useSecretReveal } from '../hooks/useSecretReveal';

const { Text } = Typography;
const MONO = 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace';
const { useBreakpoint } = Grid;

interface Props {
  open: boolean;
  detailId: number | null;
  editId: number | null;
  onClose: () => void;
  onLoaded?: () => void;
}

interface DeviceAddress {
  id: number;
  address: string;
  label?: string;
}

interface Account {
  id: number;
  username: string;
  notes?: string;
  updated_at?: string;
}

interface DeviceFile {
  id: number;
  original_filename: string;
  file_size: number;
  file_type?: string;
  upload_by_name?: string;
}

interface DeviceDetail {
  id: number;
  name: string;
  device_type?: string;
  location?: string | null;
  notes?: string | null;
  created_at?: string;
  updated_at?: string;
  is_network_involved?: boolean;
  device_level?: string;
  ips?: DeviceAddress[];
  macs?: DeviceAddress[];
  accounts?: Account[];
}

const SectionTitle = ({ icon, children }: { icon: React.ReactNode; children: React.ReactNode }) => (
  <div style={{ display: 'flex', alignItems: 'center', gap: 8, margin: '18px 0 10px' }}>
    <span
      className="icon-badge"
      style={{
        width: 24,
        height: 24,
        borderRadius: 8,
        fontSize: 12,
        background: 'linear-gradient(135deg,#3b82f6,#8b5cf6)',
        boxShadow: 'none',
      }}
    >
      {icon}
    </span>
    <span style={{ fontWeight: 650, fontSize: 14 }}>{children}</span>
  </div>
);

export default function DeviceModal({ open, detailId, editId, onClose, onLoaded }: Props) {
  const navigate = useNavigate();
  const screen = useBreakpoint();
  const [device, setDevice] = useState<DeviceDetail | null>(null);
  const [loading, setLoading] = useState(open);
  const [files, setFiles] = useState<DeviceFile[]>([]);
  const [loadedId, setLoadedId] = useState<number | null>(null);
  const narrowDetail = screen.md === false;
  const actualId = detailId || editId;
  const isView = Boolean(detailId);
  const user = useMemo(() => getStoredUser(), []);
  const canReveal = canRevealSecrets(user.role);
  const { reset: resetSecrets, ...secrets } = useSecretReveal();
  const onCloseRef = useRef(onClose);
  // xxl 下在列表中打开详情时，不随 xl 路由弹窗切入全屏遮罩层。

  useEffect(() => {
    onCloseRef.current = onClose;
  }, [onClose]);

  const handleClose = useCallback(() => {
    resetSecrets();
    onCloseRef.current();
  }, [resetSecrets]);

  useEffect(() => {
    if (!open) {
      setLoading(false);
      return;
    }
    if (!actualId) {
      navigate('/devices/new');
      onCloseRef.current();
      return;
    }
    let cancelled = false;
    let loaded = false;
    const requestId = actualId;
    setLoading(true);
    setLoadedId(null);
    setDevice(null);
    setFiles([]);
    resetSecrets();

    api
      .get('/devices/' + actualId)
      .then((res) => {
        if (!cancelled && open) {
          loaded = true;
          setLoadedId(requestId);
          setDevice({
            ...res.data,
            notes: res.data.notes ?? '',
            location: res.data.location ?? '',
            ips: res.data.ips ?? [],
            macs: res.data.macs ?? [],
            accounts: res.data.accounts ?? [],
          });
        }
      })
      .catch((err) => {
        if (!cancelled) message.error(getErrorMessage(err, '加载设备详情失败'));
      })
      .finally(() => {
        if (!cancelled && loaded) {
          setLoading(false);
          onLoaded?.();
        }
      });

    api
      .get('/devices/' + actualId + '/files')
      .then((res) => {
        if (!cancelled && open) setFiles(res.data || []);
      })
      .catch(() => {});

    return () => {
      cancelled = true;
    };
  }, [open, actualId, navigate, resetSecrets, onLoaded]);

  // 独立详情路由打开时也应能用 Esc 返回（包括残留的 ?focus=）。
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !document.querySelector('.ant-modal-wrap:has(.ant-modal-content)')) handleClose();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, handleClose]);

  const loadPassword = useCallback(async (id: number): Promise<string> => {
    try {
      const res = await api.get('/accounts/' + id + '/password');
      return res.data.password || '';
    } catch (err) {
      message.error(getErrorMessage(err, '无权查看密码或密码读取失败'));
      return '';
    }
  }, []);

  const togglePwd = async (id: number) => {
    if (!canReveal) {
      message.error('当前账号没有查看设备密码的权限');
      return;
    }
    secrets.toggle(id, () => loadPassword(id));
  };

  const copySecret = async (id: number) => {
    if (!canReveal) {
      message.error('当前账号没有查看设备密码的权限');
      return;
    }
    const password = await secrets.reveal(id, () => loadPassword(id));
    const ok = await copyText(password);
    if (ok) message.success('密码已复制（30 秒后自动隐藏）');
    else message.error('复制失败');
  };

  const acctColumns = [
    {
      title: '账号',
      dataIndex: 'username',
      key: 'username',
      width: 128,
      render: (v: string) => (
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8, maxWidth: '100%' }}>
          <Avatar size={24} style={{ background: 'linear-gradient(135deg,#3b82f6,#8b5cf6)', fontSize: 12 }}>
            {(v || '?').slice(0, 1).toUpperCase()}
          </Avatar>
          <span style={{ fontWeight: 500, minWidth: 0, overflowWrap: 'anywhere' }}>{v}</span>
        </span>
      ),
    },
    {
      title: '密码',
      key: 'password',
      width: 192,
      render: (_: unknown, record: Account) => {
        const shown = secrets.visible[record.id];
        const password = secrets.values[record.id] || '';
        const strength = shown && password ? evaluatePasswordStrength(password) : null;
        return (
          <Space size={0} wrap>
            <span
              style={{
                fontFamily: MONO,
                fontSize: 12.5,
                padding: '2px 9px',
                borderRadius: 8,
                background: 'rgba(100,116,139,0.09)',
                letterSpacing: shown ? 0 : 1.5,
                minWidth: 0, maxWidth: '100%', overflowWrap: 'anywhere',
                display: 'inline-flex', flexWrap: 'wrap',
                alignItems: 'center',
                gap: 6,
              }}
            >
              {shown ? password : '••••••••'}
              {strength && (
                <Tag color={strength.color} style={{ fontSize: 10, marginInlineEnd: 0, paddingInline: 6 }}>
                  {strength.label}
                </Tag>
              )}
            </span>
            <Button
              type="text"
              size="small"
              icon={shown ? <EyeInvisibleOutlined /> : <EyeOutlined />}
              disabled={!canReveal}
              aria-label={shown ? '隐藏密码' : '显示密码'}
              onClick={() => void togglePwd(record.id)}
            />
            <Button
              type="text"
              size="small"
              icon={<CopyOutlined />}
              disabled={!canReveal}
              aria-label="复制密码"
              title="复制密码"
              onClick={() => void copySecret(record.id)}
            />
          </Space>
        );
      },
    },
    { title: '备注', dataIndex: 'notes', key: 'notes', render: (v: string) => v || <span style={{ color: 'var(--text-muted)' }}>-</span> },
    {
      title: '更新时间',
      dataIndex: 'updated_at',
      key: 'updated_at',
      width: 128,
      render: (v: string) => <span style={{ fontSize: 12.5, color: 'var(--text-sub)' }}>{formatDateTime(v, true)}</span>,
    },
  ];

  const addressList = (items: DeviceAddress[]) =>
    items.length === 0 ? (
      <Text type="secondary">暂无记录</Text>
    ) : (
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
        {items.map((it) => (
          <span
            key={it.id}
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: 6,
              padding: '4px 6px 4px 12px',
              borderRadius: 10,
              background: 'rgba(100,116,139,0.07)',
              border: '1px solid var(--line)',
              fontFamily: MONO,
              fontSize: 12.5, flexWrap: 'wrap', maxWidth: '100%', overflowWrap: 'anywhere',
            }}
          >
            {it.address}
            {it.label && <Tag color="blue" style={{ fontSize: 11, marginInlineEnd: 0 }}>{it.label}</Tag>}
            <Button
              type="text"
              size="small"
              icon={<CopyOutlined />}
              aria-label={`复制 ${it.address}`}
              onClick={async () => {
                const ok = await copyText(it.address);
                if (ok) message.success('已复制');
                else message.error('复制失败');
              }}
            />
          </span>
        ))}
      </div>
    );

  return (
    <Modal
      className="device-detail-modal"
      open={open}
      onCancel={handleClose}
      // 宽屏（≥1600px）时详情直接嵌在右侧面板；其余宽度走页面级弹窗。
      getContainer={screen.xxl && detailId ? () => document.querySelector('.detail-pane') || document.body : undefined}
      width={screen.xxl && detailId ? '100%' : 'min(780px, 100%)'}
      centered
      styles={{
        ...(screen.xxl && detailId ? {} : {
          body: { maxHeight: 'calc(100dvh - 150px)', overflowY: 'auto', overflowX: 'hidden' },
        }),
      }}
      title={
        <div className="device-detail-title detail-modal-only">
          {device ? <div className="device-detail-heading">{device.name}</div> : <span style={{ fontWeight: 650 }}>设备详情</span>}
          <Space size={[6, 6]} wrap>
            {device?.device_type && <Tag color={TYPE_COLORS[device.device_type] || 'default'}>{device.device_type}</Tag>}
            {device?.device_level && <Tag color={LEVEL_COLORS[device.device_level] || 'default'}>{device.device_level}</Tag>}
            {device?.is_network_involved && <Tag color="red">涉网</Tag>}
          </Space>
        </div>
      }
      footer={
        <div className="device-detail-actions">
          <Button onClick={handleClose}>关闭</Button>
          {isView && canEditDevice(user.role, device?.device_level || '一级设备') && (
            <Button
              type="primary"
              className="gradient-btn"
              icon={<EditOutlined />}
              onClick={() => {
                navigate('/devices/' + actualId + '/edit');
                handleClose();
              }}
            >
              编辑设备
            </Button>
          )}
        </div>
      }
    >
      {open && !detailId && actualId && <Spin fullscreen className="detail-modal-spinner" />}
      {loading && device && loadedId === actualId ? (
        <div className="detail-modal-loader"><Spin /> 正在加载设备详情…</div>
      ) : !device ? (
        !loading || loadedId !== actualId ? (
          <div className="detail-modal-loader">设备详情未加载成功，请重试。</div>
        ) : (
          <Skeleton active paragraph={{ rows: 8 }} title={{ width: '40%' }} />
        )
      ) : (
        <>
          <Descriptions column={narrowDetail ? 1 : 2} size="small" bordered>
            <Descriptions.Item label="设备名称">{device.name}</Descriptions.Item>
            <Descriptions.Item label="位置">{device.location || '-'}</Descriptions.Item>
            <Descriptions.Item label="创建时间">{formatDateTime(device.created_at, true)}</Descriptions.Item>
            <Descriptions.Item label="更新时间">{formatDateTime(device.updated_at, true)}</Descriptions.Item>
            <Descriptions.Item label="账号数量">
              <Tag color="blue">{device.accounts?.length || 0} 个</Tag>
            </Descriptions.Item>
            <Descriptions.Item label="涉网设备">
              {device.is_network_involved ? <Tag color="red">是</Tag> : <Tag>否</Tag>}
            </Descriptions.Item>
            <Descriptions.Item label="备注" span={2}>
              {device.notes || '-'}
            </Descriptions.Item>
          </Descriptions>

          <SectionTitle icon={<GlobalOutlined />}>IP 地址</SectionTitle>
          {addressList(device.ips || [])}

          <SectionTitle icon={<HddOutlined />}>MAC 地址</SectionTitle>
          {addressList(device.macs || [])}

          <SectionTitle icon={<UserOutlined />}>账号密码</SectionTitle>
          {canReveal ? (
            <div style={{ fontSize: 12, color: 'var(--text-muted)', marginBottom: 8 }}>
              密码按需解密，显示后 30 秒自动隐藏并清除本地明文。
            </div>
          ) : (
            <div style={{ fontSize: 12, color: 'var(--text-muted)', marginBottom: 8 }}>
              当前角色无权查看密码明文，可查看账号与备注信息。
            </div>
          )}
          {(device.accounts || []).length === 0 ? <Text type="secondary">暂无账号</Text> : <>
            <div className="device-account-mobile">
              {(device.accounts || []).map((a) => {
                const strength = secrets.visible[a.id] && secrets.values[a.id] ? evaluatePasswordStrength(secrets.values[a.id]) : null;
                return (
                <div key={a.id} className="device-account-card">
                  <div className="device-account-user">
                    <Avatar size={24} style={{ background: 'linear-gradient(135deg,#3b82f6,#8b5cf6)', fontSize: 12 }}>
                      {(a.username || '?').slice(0, 1).toUpperCase()}
                    </Avatar>
                    <span>{a.username}</span>
                    {strength && <Tag color={strength.color} style={{ fontSize: 10 }}>{strength.label}</Tag>}
                  </div>
                  <div className="device-account-secret">
                    <span>{secrets.visible[a.id] ? secrets.values[a.id] || '' : '••••••••'}</span>
                    <Button type="text" size="small" icon={secrets.visible[a.id] ? <EyeInvisibleOutlined /> : <EyeOutlined />} disabled={!canReveal} aria-label={secrets.visible[a.id] ? '隐藏密码' : '显示密码'} onClick={() => void togglePwd(a.id)} />
                    <Button type="text" size="small" icon={<CopyOutlined />} disabled={!canReveal} aria-label="复制密码" onClick={() => void copySecret(a.id)} />
                  </div>
                  {a.notes && <div className="device-account-note">{a.notes}</div>}
                  {a.updated_at && <div className="device-account-note">更新于 {formatDateTime(a.updated_at, true)}</div>}
                </div>
                );
              })}
            </div>
            <div className="device-account-table">
              <Table rowKey="id" columns={acctColumns} dataSource={device.accounts || []} pagination={false} size="small" scroll={{ x: 'max-content' }} />
            </div>
          </>}

          <SectionTitle icon={<PaperClipOutlined />}>附件</SectionTitle>
          {files.length === 0 ? (
            <Text type="secondary">暂无附件</Text>
          ) : (
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
              {files.map((f) => (
                <div
                  key={f.id}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 12,
                    padding: '10px 14px',
                    borderRadius: 12,
                    background: 'rgba(100,116,139,0.05)',
                    border: '1px solid var(--line)',
                  }}
                >
                  <div className="device-file-info">
                    <span
                      className="icon-badge"
                      style={{
                        width: 30,
                        height: 30,
                        borderRadius: 9,
                        fontSize: 14,
                        background: 'linear-gradient(135deg,#06b6d4,#3b82f6)',
                        boxShadow: 'none',
                      }}
                    >
                      <FileOutlined />
                    </span>
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div className="device-file-name">{f.original_filename}</div>
                      <div style={{ color: 'var(--text-muted)', fontSize: 12, overflowWrap: 'anywhere' }}>
                        {f.file_type?.toUpperCase()} · {formatSize(f.file_size)} · {f.upload_by_name}
                      </div>
                    </div>
                  </div>
                  <Button
                    size="small"
                    type="text"
                    icon={<DownloadOutlined />}
                    aria-label={`下载 ${f.original_filename}`}
                    onClick={async () => {
                      try {
                        const res = await api.get('/files/' + f.id + '/download', { responseType: 'blob' });
                        downloadBlob(res.data, f.original_filename);
                      } catch (err) {
                        message.error(getErrorMessage(err, '下载失败'));
                      }
                    }}
                  >
                    下载
                  </Button>
                </div>
              ))}
            </div>
          )}
        </>
      )}
    </Modal>
  );
}
