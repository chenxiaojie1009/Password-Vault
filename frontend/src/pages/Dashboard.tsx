import { usePageLoad } from '../hooks/usePageLoad';
import { useState, useMemo, useCallback } from 'react';
import { Card, Tag, Skeleton, Button, Tooltip, Modal, Table, Alert, message } from 'antd';
import {
  CloudServerOutlined, KeyOutlined, TeamOutlined, FileDoneOutlined,
  LineChartOutlined, ArrowRightOutlined, PlusOutlined, HistoryOutlined,
  CloudServerOutlined as BackupIcon, RocketOutlined, SafetyCertificateOutlined,
  WarningOutlined, AuditOutlined, LockOutlined, ReloadOutlined,
} from '@ant-design/icons';
import { useNavigate } from 'react-router-dom';
import dayjs from 'dayjs';
import api from '../api/client';
import { PageHeader, StatCard, DonutChart, EmptyState, SectionCard } from '../components/ui';
import {
  ACTION_META, ROLE_LABELS, TYPE_HEX, CHART_FALLBACK_HEX, canRevealSecrets,
} from '../constants';
import { formatDateTime, getErrorMessage, getStoredUser, relativeTime } from '../utils';

import ActivityChart from '../components/ui/ActivityChart';
import './dashboard.css';

interface WeakAccount {
  device_id: number;
  device_name: string;
  account_id: number;
  account_name: string;
  score: number;
  level: string;
  feedback: string;
  updated_at?: string;
}

interface DashData {
  device_count: number;
  account_count: number;
  user_count: number;
  today_logs: number;
  network_device_count?: number;
  weak_password_count?: number;
  type_stats: Record<string, number>;
  weekly_logs?: number[];
  recent_logs: {
    id: number; username: string; action: string; target_type: string; detail: string; created_at: string;
  }[];
}

export default function Dashboard() {
  const [data, setData] = useState<DashData | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState(false);
  const [weakOpen, setWeakOpen] = useState(false);
  const [weakLoading, setWeakLoading] = useState(false);
  const [weakItems, setWeakItems] = useState<WeakAccount[]>([]);
  const [weakTotal, setWeakTotal] = useState(0);
  const navigate = useNavigate();
  const user = useMemo(() => getStoredUser(), []);
  const isAdmin = user.role === 'admin';
  const revealAllowed = canRevealSecrets(user.role);

  const load = useCallback(async (signal: AbortSignal) => {
    setLoading(true);
    setLoadError(false);
    try {
      const res = await api.get('/dashboard', { signal });
      if (!signal?.aborted) setData(res.data);
    } catch (err) {
      if (signal?.aborted) return;
      setLoadError(true);
      message.error(getErrorMessage(err, '统计数据加载失败'));
    } finally {
      if (!signal?.aborted) setLoading(false);
    }
  }, []);

  const refresh = usePageLoad(load);

  const openWeakPasswords = async () => {
    if (!revealAllowed) {
      message.info('当前账号没有查看密码的权限，请联系管理员处理弱密码账户');
      return;
    }
    setWeakOpen(true);
    setWeakLoading(true);
    try {
      const res = await api.get('/security/weak-passwords', { params: { limit: 100 } });
      setWeakItems(res.data?.items || []);
      setWeakTotal(res.data?.total ?? 0);
    } catch (err) {
      setWeakItems([]);
      setWeakTotal(0);
      message.error(getErrorMessage(err, '获取弱密码列表失败'));
    } finally {
      setWeakLoading(false);
    }
  };

  const typeEntries = Object.entries(data?.type_stats || {}).sort((a, b) => b[1] - a[1]);
  const devices = data?.device_count ?? 0;
  const accounts = data?.account_count ?? 0;
  const weak = data?.weak_password_count ?? 0;
  const weekly = data?.weekly_logs ?? [];
  const activity = data?.recent_logs ?? [];
  const types = typeEntries.map(([label, value], i) => ({
    label, value, color: TYPE_HEX[label] || CHART_FALLBACK_HEX[i % CHART_FALLBACK_HEX.length],
  }));
  const stats = [
    { title: '设备总数', value: devices, icon: <CloudServerOutlined />,
      hint: typeEntries.length + ' 种设备 · ' + (data?.network_device_count ?? 0) + ' 台涉网', onClick: () => navigate('/devices') },
    { title: '设备账号', value: accounts, icon: <KeyOutlined />,
      hint: devices ? '平均每台 ' + (accounts / devices).toFixed(1) + ' 个账号' : '尚未录入账号', onClick: () => navigate('/devices') },
    { title: '系统用户', value: data?.user_count ?? 0, icon: <TeamOutlined />,
      hint: '当前角色 · ' + (ROLE_LABELS[user.role] || user.role),
      onClick: isAdmin ? () => navigate('/users') : undefined },
    { title: '今日操作', value: data?.today_logs ?? 0, icon: <FileDoneOutlined />,
      hint: '近 7 天共 ' + weekly.reduce((a,b) => a+b, 0) + ' 次', onClick: isAdmin ? () => navigate('/audit') : undefined },
  ];
  const links = [
    { title: '设备列表', icon: <CloudServerOutlined />, path: '/devices' },
    { title: '密码历史', icon: <HistoryOutlined />, path: '/history' },
    ...(isAdmin ? [
      { title: '备份与还原', icon: <BackupIcon />, path: '/backup' },
      { title: '系统升级', icon: <RocketOutlined />, path: '/upgrade' },
    ] : []),
  ];

  return (
    <div className="dashboard">
      <PageHeader title="数据概览" subtitle={dayjs().format('YYYY年M月D日  dddd')}
        extra={<>
          <Button icon={<ReloadOutlined />} loading={loading} aria-label="刷新数据" onClick={refresh} />
          <Button type="primary" icon={<PlusOutlined />} onClick={() => navigate('/devices/new')}>添加设备</Button>
        </>} />
      {loadError && <Alert type="error" showIcon message="统计数据加载失败，请刷新重试。" style={{marginBottom:16}} />}
      {!data && loading && <Card><Skeleton active paragraph={{ rows: 6 }} /></Card>}
      {data && <>
        <div className="metric-row">
          {stats.map((s, i) => <StatCard {...s} delay={i * 45} key={s.title} />)}
        </div>
        {weak > 0 && (
          <div className="weak-notice">
            <WarningOutlined /><span>有 <b>{weak}</b> 个账号使用弱密码，建议尽快更换</span>
            <Button size="small" type="text" icon={revealAllowed ? <ArrowRightOutlined /> : <LockOutlined />}
              onClick={() => void openWeakPasswords()}>{revealAllowed ? '查看详情' : '联系管理员'}</Button>
          </div>
        )}
        <div className="dash-charts">
          <SectionCard title="操作趋势" icon={<LineChartOutlined />} extra={<span className="dash-extra">最近 7 天</span>}>
            {weekly.length > 1 ? <ActivityChart data={weekly} /> : <EmptyState title="暂无操作数据" compact />}
          </SectionCard>
          <SectionCard title="设备类型分布" icon={<CloudServerOutlined />}
            extra={<Button type="link" size="small" onClick={() => navigate('/devices')}>查看设备 <ArrowRightOutlined /></Button>}>
            {types.length ? (
              <div className="device-mix">
                <DonutChart data={types} size={154} thickness={19} centerValue={devices} centerLabel="设备总数" />
                <div className="mix-list">
                  {types.map(({label, value, color}) => (
                    <button key={label} onClick={() => navigate('/devices?type=' + encodeURIComponent(label))}>
                      <i style={{ background: color }} /><span title={label}>{label}</span>
                      <b>{value}</b><small>{Math.round(value * 100 / devices)}%</small>
                    </button>
                  ))}
                </div>
              </div>
            ) : <EmptyState title="暂无设备" description="添加设备后可查看各类型的占比" icon={<CloudServerOutlined />} />}
          </SectionCard>
        </div>
        <div className={isAdmin ? 'dash-bottom' : 'dash-bottom user-links'}>
          {isAdmin && (
            <SectionCard title="最近活动" icon={<AuditOutlined />}
              extra={<Button type="link" size="small" onClick={() => navigate('/audit')}>全部日志 <ArrowRightOutlined /></Button>}
              bodyStyle={{ paddingTop: 4, paddingBottom: 8 }}>
              <div className="stagger">
                {activity.slice(0, 5).map(log => {
                  const meta = ACTION_META[log.action];
                  return (
                    <div className="activity-row" key={log.id}>
                      <Tag color={meta?.color || 'default'}>{meta?.label || log.action}</Tag>
                      <b title={log.username}>{log.username || '系统'}</b>
                      <Tooltip title={log.detail}><span>{log.detail || log.target_type}</span></Tooltip>
                      <time title={formatDateTime(log.created_at)}>{relativeTime(log.created_at)}</time>
                    </div>
                  );
                })}
                {!activity.length && <EmptyState title="暂无活动" compact />}
              </div>
            </SectionCard>
          )}
          <SectionCard title="快捷操作" bodyStyle={{ paddingTop: 10, paddingBottom: 14 }}>
            <div className="dash-links">
              {links.map(link => <button key={link.path} onClick={() => navigate(link.path)}>
                {link.icon}{link.title}<ArrowRightOutlined />
              </button>)}
            </div>
          </SectionCard>
        </div>
      </>}

      {/* 弱密码明细 */}
      <Modal
        title={
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
            <WarningOutlined style={{ color: '#f59e0b' }} /> 弱密码账户（{weakTotal}）
          </span>
        }
        open={weakOpen}
        onCancel={() => setWeakOpen(false)}
        footer={null}
        width={760}
      >
        <div style={{ color: 'var(--text-sub)', fontSize: 12.5, marginBottom: 12 }}>
          仅展示已解密并完成强度评分的账户，不返回密码明文；建议优先更换为 8 位以上、含大小写与特殊字符的密码。
        </div>
        <Table
          rowKey="account_id"
          size="small"
          loading={weakLoading}
          dataSource={weakItems}
          pagination={false}
          scroll={{ x: 620 }}
          columns={[
            { title: '设备', dataIndex: 'device_name', width: 170, ellipsis: true },
            { title: '账号', dataIndex: 'account_name', width: 140, render: (v: string) => <Tag color="geekblue">{v}</Tag> },
            {
              title: '强度',
              dataIndex: 'level',
              width: 88,
              render: (v: string) => (
                <Tag color={v === 'weak' ? 'red' : v === 'fair' ? 'orange' : 'blue'}>
                  {v === 'weak' ? '弱' : v === 'fair' ? '一般' : '良好'}
                </Tag>
              ),
            },
            { title: '建议', dataIndex: 'feedback', ellipsis: true },
            {
              title: '更新时间',
              dataIndex: 'updated_at',
              width: 140,
              render: (v: string) => <span style={{ fontSize: 12.5, color: 'var(--text-sub)' }}>{formatDateTime(v)}</span>,
            },
            {
              title: '',
              width: 76,
              align: 'right',
              render: (_: unknown, record: WeakAccount) => (
                <Button
                  type="link"
                  size="small"
                  onClick={() => {
                    setWeakOpen(false);
                    navigate(`/devices/${record.device_id}/edit`);
                  }}
                >
                  去处理
                </Button>
              ),
            },
          ]}
          locale={{
            emptyText: (
              <EmptyState
                icon={<SafetyCertificateOutlined />}
                title="没有弱密码账户"
                description="当前可见设备的密码强度均达标"
                compact
              />
            ),
          }}
        />
        {weakTotal > weakItems.length && (
          <div style={{ color: 'var(--text-muted)', fontSize: 12, marginTop: 10 }}>
            仅展示前 {weakItems.length} 条，请逐设备检查剩余 {weakTotal - weakItems.length} 个账户。
          </div>
        )}
      </Modal>
    </div>
  );
}
