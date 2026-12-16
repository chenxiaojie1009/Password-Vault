/**
 * Index — 主容器页面（登录后）
 * 根据 currentPage 切换各功能页面，包裹在 MainFrame 中
 */
import { MainFrame, PageKey } from '../components/MainFrame';
import { DashboardPage } from './DashboardPage';
import { DeviceListPage } from './DeviceListPage';
import { DeviceFormPage } from './DeviceFormPage';
import { PasswordHistoryPage } from './PasswordHistoryPage';
import { AuditLogPage } from './AuditLogPage';
import { UserManagementPage } from './UserManagementPage';
import { BackupRestorePage } from './BackupRestorePage';
import { SystemUpgradePage } from './SystemUpgradePage';
import { getCurrentUser, isAuthed } from '../common/appstate';
import { ToastUtil, ToastState } from '../components/dialog';
import { router } from '@kit.ArkUI';
import type { StoredUser } from '../common/types';

@Entry
@Component
struct Index {
  @State currentPage: PageKey = PageKey.Dashboard;
  @State user: StoredUser | null = null;
  @State authed: boolean = false;
  @State toast: ToastState = ToastUtil.getState();
  @State showDeviceForm: boolean = false;
  @State editDeviceId: number = 0;

  aboutToAppear(): void {
    this.user = getCurrentUser();
    this.authed = isAuthed();
    if (!this.authed) {
      router.replaceUrl({ url: 'pages/LoginPage' });
    }
  }

  private onPageNavigate(p: PageKey): void {
    this.currentPage = p;
  }

  private onLogout(): void {
    this.authed = false;
    this.user = null;
    router.replaceUrl({ url: 'pages/LoginPage' });
  }

  private role(): string {
    return this.user?.role || 'viewer';
  }

  build() {
    Stack() {
      MainFrame({
        currentPage: $currentPage,
        user: this.user,
        onNavigate: (p: PageKey) => { this.onPageNavigate(p); }
      }) {
        if (this.showDeviceForm) {
          DeviceFormPage({ editId: this.editDeviceId, role: this.role(), onNavigate: (p: PageKey) => { this.onPageNavigate(p); this.showDeviceForm = false; }, onCancel: () => { this.showDeviceForm = false; } })
        } else {
          if (this.currentPage === PageKey.Dashboard) {
            DashboardPage({ role: this.role(), onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          } else if (this.currentPage === PageKey.Devices) {
            DeviceListPage({ role: this.role(), onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          } else if (this.currentPage === PageKey.History) {
            PasswordHistoryPage({ role: this.role(), onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          } else if (this.currentPage === PageKey.Audit) {
            AuditLogPage({ onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          } else if (this.currentPage === PageKey.Users) {
            UserManagementPage({ onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          } else if (this.currentPage === PageKey.Backup) {
            BackupRestorePage({ onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          } else if (this.currentPage === PageKey.Upgrade) {
            SystemUpgradePage({ onNavigate: (p: PageKey) => { this.onPageNavigate(p); } })
          }
        }
      }
      // Toast
      if (this.toast.visible) {
        Text(this.toast.message)
          .fontSize(13.5)
          .fontColor('#ffffff')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .borderRadius(12)
          .backgroundColor(this.toast.type === 'error' ? '#ef4444' : this.toast.type === 'success' ? '#10b981' : this.toast.type === 'warning' ? '#f59e0b' : '#1e293b')
          .position({ x: '50%', y: '85%' })
          .translate({ x: '-50%' })
      }
    }
    .width('100%')
    .height('100%')
  }
}
