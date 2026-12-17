import { usePageLoad } from '../hooks/usePageLoad';
import { useState, useCallback, useMemo } from 'react';
import { Table, Card, Select, Space, Tag, DatePicker, Button, Tooltip, message, Avatar } from 'antd';
import {
  HistoryOutlined, CopyOutlined, EyeOutlined, EyeInvisibleOutlined, FilterOutlined,
  CloudServerOutlined, ReloadOutlined,
} from '@ant-design/icons';
import dayjs from 'dayjs';
import api from '../api/client';
import { PageHeader, EmptyState } from '../components/ui';
import { useSecretReveal } from '../hooks/useSecretReveal';
import { canRevealSecrets } from '../constants';
import { copyText, formatDateTime, getErrorMessage, getStoredUser } from '../utils';

const { RangePicker } = DatePicker;
const MONO = 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace';

interface HistoryRecord {
  id: number;
  account_id: number;
  changed_by: number;
  changed_by_name: string;
  changed_at: string;
  reason: string;
  account_name: string;
  device_name: string;
}

export default function PasswordHistory() {
  const [data, setData] = useState<HistoryRecord[]>([]);
  const [loading, setLoading] = useState(false);
  const [devices, setDevices] = useState<{ id: number; name: string }[]>([]);
  const [deviceId, setDeviceId] = useState<number | undefined>();
  const [dateRange, setDateRange] = useState<[dayjs.Dayjs, dayjs.Dayjs] | null>(null);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);
  const [total, setTotal] = useState(0);
  const canReveal = useMemo(() => canRevealSecrets(getStoredUser().role), []);
  const { reset: resetSecrets, ...secrets } = useSecretReveal();

  const fetchDevices = useCallback(async (signal: AbortSignal) => {
    try {
      const res = await api.get('/devices', { signal, params: { page_size: 200 } });
      setDevices(res.data.items || []);
    } catch {
      /* 设备下拉失败不影响历史列表 */
    }
  }, []);

  const loadHistory = useCallback(async (signal: AbortSignal) => {
    setLoading(true);
    try {
      const params: Record<string, unknown> = { page, page_size: pageSize };
      if (deviceId) params.device_id = deviceId;
      if (dateRange) {
        params.start_date = dateRange[0].format('YYYY-MM-DD 00:00:00');
        params.end_date = dateRange[1].format('YYYY-MM-DD 23:59:59');
      }
      const res = await api.get('/password-history', { params, signal });
      if (signal.aborted) return;
      setData(res.data || []);
      setTotal(Number(res.headers['x-total-count'] || 0));
      resetSecrets();
    } catch (err) {
      if (signal.aborted) return;
      setData([]);
      setTotal(0);
      message.error(getErrorMessage(err, '获取密码历史失败'));
    } finally {
      if (!signal.aborted) setLoading(false);
    }
  }, [page, pageSize, deviceId, dateRange, resetSecrets]);

  usePageLoad(fetchDevices);
  const fetchHistory = usePageLoad(loadHistory);

  const loadPassword = useCallback(async (id: number): Promise<string> => {
    try {
      const res = await api.get('/password-history/' + id + '/password');
      return res.data.password || '';
    } catch (err) {
      message.error(getErrorMessage(err, '无权查看历史密码或密码读取失败'));
      return '';
    }
  }, []);

  const togglePassword = useCallback(
    async (id: number) => {
      if (!canReveal) {
        message.error('当前账号没有查看设备密码的权限');
        return;
      }
      await secrets.toggle(id, () => loadPassword(id));
    },
    [canReveal, secrets, loadPassword],
  );

  const columns = useMemo(
    () => [
      {
        title: '变更时间',
        dataIndex: 'changed_at',
        width: 170,
        render: (v: string) => (
          <span style={{ fontFamily: MONO, fontSize: 12.5 }}>{formatDateTime(v, true)}</span>
        ),
      },
      {
        title: '设备',
        dataIndex: 'device_name',
        width: 180,
        ellipsis: true,
        render: (v: string) => (
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
            <span
              className="icon-badge"
              style={{
                width: 26,
                height: 26,
                borderRadius: 8,
                fontSize: 13,
                background: 'var(--gradient)',
                boxShadow: 'none',
              }}
            >
              <CloudServerOutlined />
            </span>
            <span style={{ fontWeight: 500 }}>{v}</span>
          </span>
        ),
      },
      {
        title: '账号',
        dataIndex: 'account_name',
        width: 120,
        render: (v: string) => <Tag color="geekblue">{v}</Tag>,
      },
      {
        title: '旧密码',
        width: 230,
        render: (_: unknown, record: HistoryRecord) => (
          <Space size={4}>
            <span
              style={{
                fontFamily: MONO,
                fontSize: 12.5,
                padding: '2px 8px',
                borderRadius: 8,
                background: 'rgba(100,116,139,0.09)',
                color: 'var(--text-sub)',
              }}
            >
              {secrets.visible[record.id] ? secrets.values[record.id] : '••••••••'}
            </span>
            <Tooltip title={secrets.visible[record.id] ? '隐藏旧密码' : '显示旧密码'}>
              <Button
                type="text"
                size="small"
                disabled={!canReveal}
                icon={secrets.visible[record.id] ? <EyeInvisibleOutlined /> : <EyeOutlined />}
                aria-label={secrets.visible[record.id] ? '隐藏旧密码' : '显示旧密码'}
                onClick={() => void togglePassword(record.id)}
              />
            </Tooltip>
            <Tooltip title="复制旧密码">
              <Button
                type="text"
                size="small"
                disabled={!canReveal}
                icon={<CopyOutlined />}
                aria-label="复制旧密码"
                onClick={async () => {
                  const password = await secrets.reveal(record.id, () => loadPassword(record.id));
                  const ok = await copyText(password);
                  if (ok) message.success('旧密码已复制（30 秒后自动隐藏）');
                  else message.error('复制失败');
                }}
              />
            </Tooltip>
          </Space>
        ),
      },
      {
        title: '操作人',
        dataIndex: 'changed_by_name',
        width: 130,
        render: (v: string) => (
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
            <Avatar size={24} style={{ background: 'var(--gradient)', fontSize: 12 }}>
              {(v || '?').slice(0, 1)}
            </Avatar>
            {v || '-'}
          </span>
        ),
      },
      {
        title: '变更原因',
        dataIndex: 'reason',
        ellipsis: true,
        render: (v: string) => (v ? <Tag color="orange">{v}</Tag> : <span style={{ color: 'var(--text-muted)' }}>-</span>),
      },
    ],
    [canReveal, secrets, togglePassword, loadPassword],
  );

  return (
    <div>
      <PageHeader
        icon={<HistoryOutlined />}
        title="密码修改历史"
        subtitle={`共 ${total} 条改密记录 · 密码加密留档，按权限单独查看`}
        extra={
          <Space wrap>
            <Select
              placeholder="筛选设备"
              allowClear
              style={{ width: 176 }}
              value={deviceId}
              onChange={(v) => {
                setDeviceId(v);
                setPage(1);
              }}
              options={devices.map((d) => ({ label: d.name, value: d.id }))}
              suffixIcon={<FilterOutlined />}
            />
            <RangePicker
              value={dateRange}
              onChange={(vals) => {
                setDateRange(vals as [dayjs.Dayjs, dayjs.Dayjs] | null);
                setPage(1);
              }}
              placeholder={['开始日期', '结束日期']}
            />
            <Tooltip title="刷新">
              <Button icon={<ReloadOutlined />} aria-label="刷新" onClick={() => void fetchHistory()} />
            </Tooltip>
          </Space>
        }
      />

      <Card className="glass-card" styles={{ body: { padding: '4px 16px 16px' } }}>
        <Table
          rowKey="id"
          columns={columns}
          dataSource={data}
          loading={loading}
          scroll={{ x: 1000 }}
          pagination={{
            current: page,
            pageSize,
            total,
            showSizeChanger: true,
            showTotal: (t: number) => `共 ${t} 条`,
            onChange: (p, ps) => {
              setPage(p);
              if (ps !== pageSize) {
                setPageSize(ps);
                setPage(1);
              }
            },
          }}
          locale={{
            emptyText: (
              <EmptyState
                icon={<HistoryOutlined />}
                title="暂无密码修改记录"
                description="设备密码被修改后，这里会保留变更时间、操作人与旧密码"
              />
            ),
          }}
        />
      </Card>
    </div>
  );
}
