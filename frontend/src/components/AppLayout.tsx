import { Suspense, useState, useEffect, useMemo, useRef, useCallback } from 'react';
import { Outlet, useNavigate, useLocation } from 'react-router-dom';
import {
  Layout, Menu, Button, Dropdown, Modal, Form, Input, message, Grid, Tooltip, Drawer,
  Select, Avatar, Breadcrumb, Spin,
} from 'antd';
const { useBreakpoint } = Grid;
import {
  DashboardOutlined, HistoryOutlined, AuditOutlined, MenuFoldOutlined,
  MenuUnfoldOutlined, TeamOutlined, LogoutOutlined, KeyOutlined,
  CloudServerOutlined, AppstoreOutlined, ThunderboltOutlined, RocketOutlined,
  SearchOutlined, SafetyCertificateOutlined, ArrowRightOutlined, DownOutlined,
} from '@ant-design/icons';
import dayjs from 'dayjs';
import api from '../api/client';
import { generatePassword, getErrorMessage, getStoredUser } from '../utils';
import Brand from './Brand';
import PageLoading from './PageLoading';
import { ROLE_LABELS } from '../constants';
import PasswordStrengthMeter from './PasswordStrengthMeter';

const { Header, Sider, Content } = Layout;

interface NavItem {
  key: string;
  icon: React.ReactNode;
  label: string;
  admin?: boolean;
}

const NAV: NavItem[] = [
  { key: '/', icon: <DashboardOutlined />, label: '数据概览' },
  { key: '/devices', icon: <AppstoreOutlined />, label: '设备列表' },
  { key: '/history', icon: <HistoryOutlined />, label: '密码历史' },
  { key: '/audit', icon: <AuditOutlined />, label: '审计日志', admin: true },
  { key: '/users', icon: <TeamOutlined />, label: '用户管理', admin: true },
  { key: '/backup', icon: <CloudServerOutlined />, label: '备份与还原', admin: true },
  { key: '/upgrade', icon: <RocketOutlined />, label: '系统升级', admin: true },
];

const PAGE_META: Record<string, { title: string; parent?: string }> = {
  '/': { title: '数据概览' },
  '/devices': { title: '设备列表' },
  '/devices/new': { title: '添加设备', parent: '设备列表' },
  '/history': { title: '密码历史' },
  '/audit': { title: '审计日志' },
  '/users': { title: '用户管理' },
  '/backup': { title: '备份与还原' },
  '/upgrade': { title: '系统升级' },
};

function HeaderClock() {
  const [now, setNow] = useState(() => dayjs());
  useEffect(() => {
    const timer = setInterval(() => setNow(dayjs()), 1000);
    return () => clearInterval(timer);
  }, []);
  return <time className="header-clock">{now.format('MM月DD日 ddd  HH:mm:ss')}</time>;
}

export default function AppLayout() {
  const [collapsed, setCollapsed] = useState(false);
  // WebView 可能用宽视口显示；平板/小窗/横向窄屏改为抽屉导航，避免固定侧栏挤占列表。
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [compact, setCompact] = useState(() => window.matchMedia('(max-width: 991px), (max-height: 500px) and (pointer: coarse)').matches);
  const [pwdModalOpen, setPwdModalOpen] = useState(false);
  const [pwdForm] = Form.useForm();
  const [quickNav, setQuickNav] = useState<string | undefined>(undefined);
  const [deviceOptions, setDeviceOptions] = useState<{ label: string; value: string }[]>([]);
  const [deviceLoading, setDeviceLoading] = useState(false);
  const searchRef = useRef<React.ComponentRef<typeof Select>>(null);
  const navigate = useNavigate();
  const location = useLocation();
  const screens = useBreakpoint();
  const isMobile = !screens.md;
  const user = useMemo(() => getStoredUser(), []);
  const newPwd = Form.useWatch('new_password', pwdForm);
  const authed = Boolean(localStorage.getItem('token'));

  useEffect(() => {
    if (!authed) navigate('/login');
  }, [authed, navigate]);

  useEffect(() => {
    const query = window.matchMedia('(max-width: 991px), (max-height: 500px) and (pointer: coarse)');
    const sync = () => {
      setCompact(query.matches || document.documentElement.clientWidth < 900);
      const header = document.getElementById('app-header');
      if (header) document.documentElement.style.setProperty('--detail-header-height', `${header.offsetHeight}px`);
    };
    sync();
    const style = document.documentElement.style;
    const observer = new ResizeObserver(sync);
    const header = document.getElementById('app-header');
    if (header) observer.observe(header);
    query.addEventListener('change', sync);
    window.addEventListener('resize', sync);
    return () => {
      observer.disconnect();
      query.removeEventListener('change', sync);
      window.removeEventListener('resize', sync);
      style.removeProperty('--detail-header-height');
    };
  }, []);

  // Ctrl/Cmd + K 聚焦快速搜索
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        searchRef.current?.focus();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  const menuItems = useMemo(
    () => NAV.filter((i) => !i.admin || user.role === 'admin').map(({ key, icon, label }) => ({ key, icon, label })),
    [user.role],
  );

  // 设备搜索按需加载（首次展开下拉框时拉取），避免每个页面都请求
  const loadDeviceOptions = useCallback(async () => {
    if (deviceLoading || deviceOptions.length) return;
    setDeviceLoading(true);
    try {
      const res = await api.get('/devices', { params: { page_size: 200 } });
      const items = (res.data?.items || []) as Array<{
        id: number; name: string; device_type: string; ip_address?: string;
      }>;
      setDeviceOptions(
        items.map((d) => ({
          label: `${d.name}${d.ip_address ? ` · ${d.ip_address}` : ''}（${d.device_type}）`,
          value: `device:${d.id}`,
        })),
      );
    } catch {
      /* 设备搜索失败不打扰用户，页面导航仍然可用 */
    } finally {
      setDeviceLoading(false);
    }
  }, [deviceLoading, deviceOptions.length]);

  const searchOptions = useMemo(
    () => [
      {
        label: '页面导航',
        options: menuItems.map((m) => ({ label: m.label, value: `page:${m.key}` })),
      },
      ...(deviceOptions.length
        ? [{ label: '设备（输入名称 / IP 搜索）', options: deviceOptions }]
        : []),
    ],
    [menuItems, deviceOptions],
  );

  const pageMeta = useMemo(() => {
    if (/^\/devices\/\d+\/edit$/.test(location.pathname)) return { title: '编辑设备', parent: '设备列表' };
    if (/^\/devices\/\d+$/.test(location.pathname)) return { title: '设备详情', parent: '设备列表' };
    return PAGE_META[location.pathname] || { title: '设备管理器' };
  }, [location.pathname]);

  const handleLogout = () => {
    localStorage.removeItem('token');
    localStorage.removeItem('user');
    message.success('已退出登录');
    navigate('/login');
  };

  const handleChangePassword = async (values: { old_password: string; new_password: string }) => {
    try {
      await api.post('/auth/change-password', values);
      message.success('密码修改成功');
      setPwdModalOpen(false);
      pwdForm.resetFields();
    } catch (err) {
      message.error(getErrorMessage(err, '修改失败'));
    }
  };

  const userMenuItems = [
    { key: 'role', label: `身份：${ROLE_LABELS[user.role] || user.role}`, disabled: true },
    { type: 'divider' as const },
    { key: 'changepwd', icon: <KeyOutlined />, label: '修改密码' },
    { type: 'divider' as const },
    { key: 'logout', icon: <LogoutOutlined />, label: '退出登录', danger: true },
  ];

  const handleUserMenu = ({ key }: { key: string }) => {
    if (key === 'logout') handleLogout();
    if (key === 'changepwd') setPwdModalOpen(true);
  };

  const go = (key: string) => {
    navigate(key);
    setDrawerOpen(false);
  };

  const handleQuickSelect = (value: string) => {
    setQuickNav(undefined);
    if (value.startsWith('device:')) {
      navigate(`/devices?focus=${value.slice(7)}`);
    } else if (value.startsWith('page:')) {
      go(value.slice(5));
    }
  };

  /* ------------------------------ 侧边导航 ------------------------------ */
  const sideNav = (isCollapsed: boolean) => (
    <div className={isCollapsed ? 'side-nav mini-nav' : 'side-nav'}>
      <div className="sider-logo"><Brand compact={isCollapsed} /></div>
      <nav aria-label="主导航">
        {['工作台', '系统管理'].map((label, i) => {
          const items = i === 0 ? menuItems.slice(0, 3) : menuItems.slice(3);
          return items.length > 0 && (
            <div className="menu-group" key={label}>
              {!isCollapsed && <div className="menu-caption">{label}</div>}
              <Menu theme="dark" mode="inline"
                selectedKeys={[pageMeta.parent ? '/devices' : location.pathname]}
                items={items} onClick={({ key }) => go(key)} />
            </div>
          );
        })}
      </nav>
      <div className="nav-footer">
        <Tooltip title="修改密码" placement="right">
          <Button type="text" icon={<KeyOutlined />} aria-label="修改密码" onClick={() => setPwdModalOpen(true)}>
            {!isCollapsed && '修改密码'}
          </Button>
        </Tooltip>
        <Tooltip title="退出登录" placement="right">
          <Button type="text" icon={<LogoutOutlined />} aria-label="退出登录" onClick={handleLogout}>
            {!isCollapsed && '退出登录'}
          </Button>
        </Tooltip>
      </div>
    </div>
  );

  return (
    <Layout style={{ minHeight: '100vh', background: 'transparent' }}>
      {compact ? (
        <Drawer
          placement="left"
          width={248}
          open={drawerOpen}
          onClose={() => setDrawerOpen(false)}
          closable={false}
          styles={{
            body: { padding: 0, background: 'var(--sider-bg)', display: 'flex', flexDirection: 'column' },
            wrapper: { boxShadow: '0 0 60px rgba(2,6,23,0.5)' },
          }}
        >
          {sideNav(false)}
        </Drawer>
      ) : (
        <Sider
          trigger={null}
          collapsible
          collapsed={collapsed}
          theme="dark"
          width={218}
          className="app-sider"
          style={{
            background: 'var(--sider-bg)',
            position: 'sticky',
            top: 0,
            height: '100vh',
            overflow: 'hidden',
          }}
        >
          {sideNav(collapsed)}
        </Sider>
      )}

      <Layout style={{ background: 'transparent', minWidth: 0 }}>
        <Header
          id="app-header"
          className="app-header"
          style={{
            padding: isMobile ? '0 12px' : '0 22px',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            gap: 12,
            background: '#fff',
            borderBottom: '1px solid var(--line)',
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, minWidth: 0 }}>
            <Button
              type="text"
              icon={compact || collapsed ? <MenuUnfoldOutlined /> : <MenuFoldOutlined />}
              onClick={() => (compact ? setDrawerOpen(true) : setCollapsed(!collapsed))}
              style={{ fontSize: 16 }}
              aria-label="切换导航"
            />
            <Breadcrumb
              items={[
                ...(!compact ? [{ title: menuItems.slice(3).some(item => item.key === location.pathname) ? '系统管理' : '工作台' }] : []),
                ...(pageMeta.parent
                  ? [{
                      title: (
                        <span
                          className="crumb-link"
                          onClick={() => navigate('/devices')}
                          role="link"
                          tabIndex={0}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter' || e.key === ' ') navigate('/devices');
                          }}
                        >
                          {pageMeta.parent}
                        </span>
                      ),
                    }]
                  : []),
                { title: <span style={{ color: 'var(--text)', fontWeight: 600 }}>{pageMeta.title}</span> },
              ]}
              style={{ fontSize: 13, minWidth: 0 }}
            />
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            {screens.md && (
              <Select
                ref={searchRef}
                showSearch
                variant="filled"
                placeholder="搜索页面或设备"
                suffixIcon={
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}>
                    <span className="kbd">Ctrl</span>
                    <span className="kbd">K</span>
                  </span>
                }
                prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
                style={{ width: screens.xl ? 268 : 210 }}
                options={searchOptions}
                notFoundContent={deviceLoading ? <Spin size="small" /> : '没有匹配的页面或设备'}
                filterOption={(input, option) =>
                  String(option?.label ?? '').toLowerCase().includes(input.toLowerCase())
                }
                onDropdownVisibleChange={(open) => {
                  if (open) void loadDeviceOptions();
                }}
                onSelect={handleQuickSelect}
                value={quickNav}
              />
            )}
            {screens.xl && <HeaderClock />}
            <Dropdown menu={{ items: userMenuItems, onClick: handleUserMenu }} placement="bottomRight">
              <Button
                type="text"
                style={{ display: 'flex', alignItems: 'center', gap: 8, paddingInline: 6, height: 38, borderRadius: 10 }}
              >
                <Avatar size={28} style={{ background: '#d8f4ef', color: '#00766c', fontSize: 14, fontWeight: 600 }}>
                  {(user.display_name || user.username || '?').slice(0, 1).toUpperCase()}
                </Avatar>
                {!isMobile && <span className="header-user">{user.display_name || user.username}</span>}
                <DownOutlined style={{ fontSize: 10, color: 'var(--text-muted)' }} />
              </Button>
            </Dropdown>
          </div>
        </Header>

        <Content
          style={{
            padding: compact ? '20px 14px' : '26px clamp(22px, 2.5vw, 44px) 36px',
            minHeight: 280,
            overflow: 'visible',
          }}
        >
          <div className="content-shell">
            {authed ? (
              <div key={location.pathname} className={/^\/devices\/\d+$/.test(location.pathname) ? undefined : 'page-transition'}>
                <Suspense fallback={<PageLoading />}><Outlet /></Suspense>
              </div>
            ) : null}
          </div>
        </Content>
      </Layout>

      <Modal
        title={
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
            <KeyOutlined style={{ color: 'var(--primary)' }} /> 修改密码
          </span>
        }
        open={pwdModalOpen}
        onCancel={() => {
          setPwdModalOpen(false);
          pwdForm.resetFields();
        }}
        footer={null}
        width={420}
      >
        <Form form={pwdForm} onFinish={handleChangePassword} layout="vertical" style={{ marginTop: 8 }}>
          <Form.Item name="old_password" label="当前密码" rules={[{ required: true, message: '请输入当前密码' }]}>
            <Input.Password prefix={<KeyOutlined />} placeholder="输入当前密码" />
          </Form.Item>
          <Form.Item
            name="new_password"
            label={
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                新密码
                <Tooltip title="生成强密码">
                  <Button
                    size="small"
                    type="link"
                    icon={<ThunderboltOutlined />}
                    style={{ padding: 0 }}
                    aria-label="生成强密码"
                    onClick={() => {
                      const pwd = generatePassword();
                      pwdForm.setFieldValue('new_password', pwd);
                      pwdForm.setFieldValue('confirm', pwd);
                    }}
                  />
                </Tooltip>
              </span>
            }
            rules={[
              { required: true, min: 6, message: '至少6位' },
              ({ getFieldValue }) => ({
                validator(_, value) {
                  if (!value || value !== getFieldValue('old_password')) return Promise.resolve();
                  return Promise.reject(new Error('新密码不能与旧密码相同'));
                },
              }),
            ]}
          >
            <Input.Password prefix={<SafetyCertificateOutlined />} placeholder="输入新密码（至少6位）" />
          </Form.Item>
          <PasswordStrengthMeter password={newPwd || ''} />
          <Form.Item
            name="confirm"
            dependencies={['new_password']}
            label="确认新密码"
            style={{ marginTop: 14 }}
            rules={[
              { required: true },
              ({ getFieldValue }) => ({
                validator(_, value) {
                  if (!value || getFieldValue('new_password') === value) return Promise.resolve();
                  return Promise.reject(new Error('两次密码不一致'));
                },
              }),
            ]}
          >
            <Input.Password prefix={<SafetyCertificateOutlined />} placeholder="再次输入新密码" />
          </Form.Item>
          <Button type="primary" className="gradient-btn" htmlType="submit" block icon={<ArrowRightOutlined />}>
            确认修改
          </Button>
        </Form>
      </Modal>
    </Layout>
  );
}
