import { usePageLoad } from '../hooks/usePageLoad';
import { useState, useCallback, useMemo } from 'react';
import { Table, Card, Input, Select, Space, Tag, DatePicker, Grid, Avatar, Button, Tooltip, message } from 'antd';
const { useBreakpoint } = Grid;
import { AuditOutlined, SearchOutlined, DownloadOutlined, ReloadOutlined } from '@ant-design/icons';
import dayjs from 'dayjs';
import api from '../api/client';
import { PageHeader, EmptyState } from '../components/ui';
import { ACTION_COLORS, ACTION_LABELS } from '../constants';
import { useDebouncedValue } from '../hooks/useDebounce';
import { downloadBlob, formatDateTime, getErrorMessage } from '../utils';

const { RangePicker } = DatePicker;
const MONO = 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace';

interface LogRecord {
  id: number;
  username: string;
  action: string;
  target_type: string;
  target_id: number | null;
  detail: string;
  ip_address: string;
  created_at: string;
}

const DATE_PRESETS: { label: string; value: [dayjs.Dayjs, dayjs.Dayjs] }[] = [
  { label: '今天', value: [dayjs().startOf('day'), dayjs().endOf('day')] },
  { label: '近 7 天', value: [dayjs().subtract(6, 'day').startOf('day'), dayjs().endOf('day')] },
  { label: '近 30 天', value: [dayjs().subtract(29, 'day').startOf('day'), dayjs().endOf('day')] },
];

export default function AuditLog() {
  const [data, setData] = useState<LogRecord[]>([]);
  const [loading, setLoading] = useState(false);
  const [actionFilter, setActionFilter] = useState<string | undefined>();
  const [userInput, setUserInput] = useState('');
  const userFilter = useDebouncedValue(userInput.trim(), 400);
  const [dateRange, setDateRange] = useState<[dayjs.Dayjs, dayjs.Dayjs] | null>(null);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);
  const [total, setTotal] = useState(0);
  const screens = useBreakpoint();
  const isMobile = !screens.md;

  const buildFilters = useCallback(() => {
    const params: Record<string, unknown> = {};
    if (actionFilter) params.action = actionFilter;
    if (userFilter) params.username = userFilter;
    if (dateRange) {
      params.start_date = dateRange[0].format('YYYY-MM-DD 00:00:00');
      params.end_date = dateRange[1].format('YYYY-MM-DD 23:59:59');
    }
    return params;
  }, [actionFilter, userFilter, dateRange]);

  const loadLogs = useCallback(async (signal: AbortSignal) => {
    setLoading(true);
    try {
      const res = await api.get('/audit-logs', {
        signal,
        params: { ...buildFilters(), page, page_size: pageSize },
      });
      if (signal.aborted) return;
      setData(res.data || []);
      setTotal(Number(res.headers['x-total-count'] || 0));
    } catch (err) {
      if (signal.aborted) return;
      setData([]);
      setTotal(0);
      message.error(getErrorMessage(err, '获取审计日志失败'));
    } finally {
      if (!signal.aborted) setLoading(false);
    }
  }, [buildFilters, page, pageSize]);

  const fetchLogs = usePageLoad(loadLogs);

  const handleExport = async () => {
    try {
      const res = await api.get('/audit-logs/export', {
        params: buildFilters(),
        responseType: 'blob',
      });
      downloadBlob(res.data, `审计日志_${dayjs().format('YYYYMMDD_HHmmss')}.csv`, 'text/csv;charset=utf-8');
      message.success('审计日志已导出');
    } catch (err) {
      message.error(getErrorMessage(err, '导出审计日志失败'));
    }
  };

  const columns = useMemo(
    () => [
      {
        title: '时间',
        dataIndex: 'created_at',
        width: 176,
        render: (v: string) => (
          <span style={{ fontFamily: MONO, fontSize: 12.5 }}>{formatDateTime(v, true)}</span>
        ),
      },
      {
        title: '用户',
        dataIndex: 'username',
        width: 140,
        render: (v: string) => (
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
            <Avatar size={24} style={{ background: 'var(--gradient)', fontSize: 12 }}>
              {(v || '?').slice(0, 1).toUpperCase()}
            </Avatar>
            <span style={{ fontWeight: 500 }}>{v || '-'}</span>
          </span>
        ),
      },
      {
        title: '操作',
        dataIndex: 'action',
        width: 126,
        render: (v: string) => <Tag color={ACTION_COLORS[v] || 'default'}>{ACTION_LABELS[v] || v}</Tag>,
      },
      { title: '对象', dataIndex: 'target_type', width: 88, render: (v: string) => v || '-' },
      { title: '详情', dataIndex: 'detail', ellipsis: true },
      {
        title: 'IP',
        dataIndex: 'ip_address',
        width: 140,
        render: (v: string) => (
          <span style={{ fontFamily: MONO, fontSize: 12.5, color: 'var(--text-sub)' }}>{v || '-'}</span>
        ),
      },
    ],
    [],
  );

  return (
    <div>
      <PageHeader
        icon={<AuditOutlined />}
        title="操作日志审计"
        subtitle={`共 ${total} 条操作记录 · 登录、增删改、导出全程留痕`}
        extra={
          <Space wrap>
            <Input
              placeholder="搜索用户"
              prefix={<SearchOutlined />}
              value={userInput}
              allowClear
              onChange={(e) => { setUserInput(e.target.value); setPage(1); }}
              style={{ width: isMobile ? 130 : 168 }}
            />
            <Select
              placeholder="操作类型"
              allowClear
              style={{ width: isMobile ? 110 : 140 }}
              value={actionFilter}
              onChange={(v) => {
                setActionFilter(v);
                setPage(1);
              }}
              options={Object.entries(ACTION_LABELS).map(([k, v]) => ({ label: v, value: k }))}
            />
            <RangePicker
              value={dateRange}
              onChange={(vals) => {
                setDateRange(vals as [dayjs.Dayjs, dayjs.Dayjs] | null);
                setPage(1);
              }}
              presets={DATE_PRESETS}
              placeholder={['开始日期', '结束日期']}
              style={{ width: isMobile ? 200 : undefined }}
            />
            <Tooltip title="刷新">
              <Button icon={<ReloadOutlined />} aria-label="刷新" onClick={() => void fetchLogs()} />
            </Tooltip>
            <Button icon={<DownloadOutlined />} onClick={() => void handleExport()}>
              导出 CSV
            </Button>
          </Space>
        }
      />

      <Card className="glass-card" styles={{ body: { padding: '4px 16px 16px' } }}>
        <Table
          rowKey="id"
          columns={columns}
          dataSource={data}
          loading={loading}
          scroll={{ x: 860 }}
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
                icon={<AuditOutlined />}
                title="暂无操作日志"
                description="调整筛选条件，或等待新的操作产生记录"
              />
            ),
          }}
        />
      </Card>
    </div>
  );
}
