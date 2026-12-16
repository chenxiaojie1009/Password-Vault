import { lazy, Suspense } from 'react';
import { HashRouter, Routes, Route, Navigate } from 'react-router-dom';
import { ConfigProvider } from 'antd';
import zhCN from 'antd/locale/zh_CN';
import { appTheme } from './theme';
import AppLayout from './components/AppLayout';
import PageLoading from './components/PageLoading';

// 页面按需加载，减少首屏体积；AppLayout 保持同步加载，避免导航闪烁
const Login = lazy(() => import('./pages/Login'));
const Dashboard = lazy(() => import('./pages/Dashboard'));
const DeviceList = lazy(() => import('./pages/DeviceList'));
const DeviceForm = lazy(() => import('./pages/DeviceForm'));
const DeviceDetail = lazy(() => import('./pages/DeviceDetailPage'));
const PasswordHistory = lazy(() => import('./pages/PasswordHistory'));
const AuditLog = lazy(() => import('./pages/AuditLog'));
const UserManagement = lazy(() => import('./pages/UserManagement'));
const BackupRestore = lazy(() => import('./pages/BackupRestore'));
const SystemUpgrade = lazy(() => import('./pages/SystemUpgrade'));

function App() {
  return (
    <ConfigProvider locale={zhCN} theme={appTheme}>
      <HashRouter>
        <Suspense fallback={<PageLoading full />}>
          <Routes>
            <Route path="/login" element={<Login />} />
            <Route element={<AppLayout />}>
              <Route path="/" element={<Dashboard />} />
              <Route path="/devices" element={<DeviceList />} />
              <Route path="/devices/new" element={<DeviceForm />} />
              <Route path="/devices/:id" element={<DeviceDetail />} />
              <Route path="/devices/:id/edit" element={<DeviceForm />} />
              <Route path="/history" element={<PasswordHistory />} />
              <Route path="/audit" element={<AuditLog />} />
              <Route path="/users" element={<UserManagement />} />
              <Route path="/backup" element={<BackupRestore />} />
              <Route path="/upgrade" element={<SystemUpgrade />} />
            </Route>
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </Suspense>
      </HashRouter>
    </ConfigProvider>
  );
}

export default App;
