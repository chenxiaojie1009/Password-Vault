/**
 * 主框架 — 侧边栏导航 + 顶部栏 + 内容区
 * 与前端 AppLayout 对齐：导航菜单、面包屑、用户菜单、修改密码、退出
 */
import { Theme } from './theme';
import { DmButton } from './base';
import { ConfirmDialog } from './dialog';
import { ROLE_LABELS, ROLE_COLORS } from '../common/constants';
import { getCurrentUser, logoutState } from '../common/appstate';
import type { StoredUser } from '../common/types';
import { changeMyPassword, hostOf, getServerOrigin } from '../net/api';
import { PasswordStrengthMeter } from './charts';
import { getTrustedCert } from '../data/storage';

export enum PageKey {
  Dashboard = 'dashboard',
  Devices = 'devices',
  History = 'history',
  Audit = 'audit',
  Users = 'users',
  Backup = 'backup',
  Upgrade = 'upgrade',
}

interface NavItem {
  key: PageKey;
  icon: string;
  label: string;
  admin: boolean;
}

interface PageMeta {
  title: string;
  parent: string;
}

@Component
export struct MainFrame {
  @Link currentPage: PageKey;
  @Prop user: StoredUser | null = null;
  @State collapsed: boolean = false;
  @State pwdModalOpen: boolean = false;
  @State serverDialogOpen: boolean = false;
  @State exitDialogOpen: boolean = false;
  @State certDialogOpen: boolean = false;
  @State certInfo: string = '';
  @State now: string = '';
  @State oldPwd: string = '';
  @State newPwd: string = '';
  @State confirmPwd: string = '';
  @State saving: boolean = false;
  @State serverInput: string = '';
  @State trustedFingerprint: string = '';
  private timer: number = -1;
  onNavigate: (p: PageKey) => void = () => {};
  @BuilderParam content: () => void;

  private navItems: NavItem[] = [
    { key: PageKey.Dashboard, icon: '📊', label: '数据概览', admin: false },
    { key: PageKey.Devices, icon: '🖥️', label: '设备列表', admin: false },
    { key: PageKey.History, icon: '🕐', label: '密码历史', admin: false },
    { key: PageKey.Audit, icon: '📋', label: '审计日志', admin: true },
    { key: PageKey.Users, icon: '👥', label: '用户管理', admin: true },
    { key: PageKey.Backup, icon: '💾', label: '备份与还原', admin: true },
    { key: PageKey.Upgrade, icon: '🚀', label: '系统升级', admin: true },
  ];

  private pageMeta(): PageMeta {
    const m: Map<string, PageMeta> = new Map<string, PageMeta>([
      [PageKey.Dashboard, { title: '数据概览', parent: '' }],
      [PageKey.Devices, { title: '设备列表', parent: '' }],
      [PageKey.History, { title: '密码修改历史', parent: '' }],
      [PageKey.Audit, { title: '操作日志审计', parent: '' }],
      [PageKey.Users, { title: '用户管理', parent: '' }],
      [PageKey.Backup, { title: '备份与还原', parent: '' }],
      [PageKey.Upgrade, { title: '系统升级', parent: '' }],
    ]);
    const hit = m.get(this.currentPage);
    if (hit) {
      return hit;
    }
    return { title: '设备管理器', parent: '' };
  }

  private roleLabel(): string {
    if (!this.user) return '';
    return ROLE_LABELS[this.user.role] ?? this.user.role;
  }

  private roleColor(): string {
    if (!this.user) return Theme.TEXT_MUTED;
    return ROLE_COLORS[this.user.role] ?? Theme.TEXT_MUTED;
  }

  private initials(): string {
    if (!this.user) return '?';
    const n = this.user.display_name || this.user.username || '?';
    return n.slice(0, 1).toUpperCase();
  }

  private canReveal(): boolean {
    return this.user !== null && (this.user.role === 'admin' || this.user.role === 'operator');
  }

  async aboutToAppear(): Promise<void> {
    this.user = getCurrentUser();
    this.startClock();
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
    }
  }

  private startClock(): void {
    const update = () => {
      const d = new Date();
      const p = (n: number): string => n < 10 ? '0' + n : '' + n;
      this.now = `${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
    };
    update();
    this.timer = setInterval(update, 1000);
  }

  private filteredNav(): NavItem[] {
    return this.navItems.filter((i: NavItem) => !i.admin || (this.user !== null && this.user.role === 'admin'));
  }

  private async doChangePassword(): Promise<void> {
    if (this.newPwd.length < 6) {
      return;
    }
    if (this.newPwd !== this.confirmPwd) {
      return;
    }
    if (this.newPwd === this.oldPwd) {
      return;
    }
    this.saving = true;
    try {
      await changeMyPassword(this.oldPwd, this.newPwd);
      this.pwdModalOpen = false;
      this.oldPwd = '';
      this.newPwd = '';
      this.confirmPwd = '';
    } finally {
      this.saving = false;
    }
  }

  private async doLogout(): Promise<void> {
    await logoutState();
    this.user = null;
    this.exitDialogOpen = false;
    // 由父组件监听 user 变化跳转登录
  }

  private async showServerDialog(): Promise<void> {
    this.serverInput = getServerOrigin();
    this.serverDialogOpen = true;
  }

  private async showCertInfo(): Promise<void> {
    const host = hostOf(getServerOrigin());
    this.trustedFingerprint = await getTrustedCert(host);
    this.certInfo = `服务器：${host || '-'}\n已确认指纹：${this.trustedFingerprint || '尚未确认'}`;
    this.certDialogOpen = true;
  }

  build() {
    Stack() {
      Row() {
        // 侧边栏
        Column() {
          // Logo
          Row({ space: 10 }) {
            Text('🛡️')
              .fontSize(22)
              .width(38)
              .height(38)
              .textAlign(TextAlign.Center)
              .borderRadius(11)
              .linearGradient({ angle: 135, colors: [['#3b82f6', 0], ['#8b5cf6', 1]] })
              .shadow({ radius: 12, color: 'rgba(99,102,241,0.55)', offsetX: 0, offsetY: 6 })
            if (!this.collapsed) {
              Column() {
                Text('设备管理器').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#ffffff')
                Text('DEVICE MANAGER').fontSize(10).fontColor('rgba(255,255,255,0.42)').letterSpacing(0.6)
              }
              .alignItems(HorizontalAlign.Start)
            }
          }
          .width('100%')
          .height(62)
          .padding({ left: this.collapsed ? 0 : 18, right: 12 })
          .justifyContent(this.collapsed ? FlexAlign.Center : FlexAlign.Start)
          .border({ width: { bottom: 1 }, color: 'rgba(255,255,255,0.08)' })

          // 导航
          Scroll() {
            Column() {
              ForEach(this.filteredNav(), (item: NavItem) => {
                Row({ space: 10 }) {
                  // 选中指示条
                  Column()
                    .width(3)
                    .height(20)
                    .borderRadius(2)
                    .linearGradient({ angle: 90, colors: [['#3b82f6', 0], ['#8b5cf6', 1]] })
                    .opacity(this.currentPage === item.key ? 1 : 0)
                  Text(item.icon).fontSize(18)
                  if (!this.collapsed) {
                    Text(item.label).fontSize(14).fontColor(this.currentPage === item.key ? '#ffffff' : 'rgba(255,255,255,0.6)')
                      .fontWeight(this.currentPage === item.key ? FontWeight.Medium : FontWeight.Normal)
                  }
                }
                .width('100%')
                .height(44)
                .padding({ left: this.collapsed ? 0 : 11, right: 12 })
                .justifyContent(this.collapsed ? FlexAlign.Center : FlexAlign.Start)
                .borderRadius(Theme.RADIUS_SM)
                .margin({ left: 8, right: 8, top: 4 })
                .backgroundColor(this.currentPage === item.key ? 'rgba(59,130,246,0.22)' : 'transparent')
                .onClick(() => this.onNavigate(item.key))
              })
            }
            .width('100%')
            .padding({ top: 10 })
          }
          .layoutWeight(1)
          .width('100%')

          // 底部用户区
          if (this.user) {
            Row({ space: 10 }) {
              Text(this.initials())
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#ffffff')
                .width(32)
                .height(32)
                .textAlign(TextAlign.Center)
                .borderRadius(16)
                .linearGradient({ angle: 135, colors: [['#10b981', 0], ['#3b82f6', 1]] })
              if (!this.collapsed) {
                Column() {
                  Text(this.user.display_name || this.user.username).fontSize(13).fontColor('#ffffff').fontWeight(FontWeight.Medium)
                  Text(this.roleLabel()).fontSize(11).fontColor('rgba(255,255,255,0.5)')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              if (!this.collapsed) {
                Text('⏻').fontSize(16).fontColor('rgba(255,255,255,0.55)')
                  .onClick(() => { this.exitDialogOpen = true; })
              }
            }
            .width('100%')
            .padding(this.collapsed ? 10 : '12px 14px')
            .justifyContent(this.collapsed ? FlexAlign.Center : FlexAlign.Start)
            .margin(this.collapsed ? '0 12px 16px' : '0 14px 16px')
            .borderRadius(Theme.RADIUS_MD)
            .backgroundColor('rgba(255,255,255,0.06)')
          }
        }
        .width(this.collapsed ? 64 : 220)
        .height('100%')
        .backgroundColor(Theme.BG_SIDEBAR)

        // 主区
        Column() {
          // 顶部栏
          Row() {
            DmButton({ text: this.collapsed ? '☰' : '☰', type: 'text', onTap: () => { this.collapsed = !this.collapsed; } })
            Row({ space: 8 }) {
              if (this.pageMeta().parent) {
                Text(this.pageMeta().parent).fontSize(13).fontColor(Theme.PRIMARY).onClick(() => this.onNavigate(PageKey.Devices))
                Text('›').fontSize(13).fontColor(Theme.TEXT_MUTED)
              }
              Text(this.pageMeta().title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT)
            }
            .layoutWeight(1)
            // 服务器状态
            DmButton({ text: '🔗 服务器', type: 'text', btnSize: 'sm', onTap: () => { this.showServerDialog(); } })
            // 时钟
            Text(this.now).fontSize(12).fontColor(Theme.TEXT_MUTED).padding({ left: 8, right: 8 })
            // 用户菜单
            DmButton({ text: this.user ? `${this.user.display_name || this.user.username} · ${this.roleLabel()}` : '用户', type: 'text', btnSize: 'sm', onTap: () => { this.pwdModalOpen = true; } })
          }
          .width('100%')
          .height(56)
          .padding({ left: 12, right: 16 })
          .backgroundColor('rgba(255,255,255,0.82)')
          .border({ width: { bottom: 1 }, color: Theme.LINE })

          // 内容
          Scroll() {
            Column() {
              this.content()
            }
            .width('100%')
            .padding(16)
          }
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(Theme.BG_PAGE)
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .height('100%')

      // 修改密码弹窗
      if (this.pwdModalOpen) {
        this.PwdModal()
      }
      // 服务器设置弹窗
      if (this.serverDialogOpen) {
        this.ServerDialog()
      }
      // 退出确认
      ConfirmDialog({
        visible: this.exitDialogOpen,
        title: '退出确认',
        message: '确定要退出登录吗？',
        confirmText: '确认退出',
        cancelText: '取消',
        onConfirm: () => { this.doLogout(); },
        onCancel: () => { this.exitDialogOpen = false; }
      })
      // 证书信息
      ConfirmDialog({
        visible: this.certDialogOpen,
        title: '证书指纹',
        message: this.certInfo,
        confirmText: '关闭',
        cancelText: '',
        onConfirm: () => { this.certDialogOpen = false; },
        onCancel: () => { this.certDialogOpen = false; }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  PwdModal() {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)').onClick(() => { this.pwdModalOpen = false; })
      Column({ space: 14 }) {
        Text('修改密码').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        TextInput({ text: this.oldPwd, placeholder: '当前密码' })
          .type(InputType.Password)
          .width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
          .onChange((v: string) => { this.oldPwd = v; })
        TextInput({ text: this.newPwd, placeholder: '新密码（至少6位）' })
          .type(InputType.Password)
          .width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
          .onChange((v: string) => { this.newPwd = v; })
        PasswordStrengthMeter({ password: this.newPwd })
        TextInput({ text: this.confirmPwd, placeholder: '确认新密码' })
          .type(InputType.Password)
          .width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
          .onChange((v: string) => { this.confirmPwd = v; })
        Row({ space: 12 }) {
          DmButton({ text: '取消', type: 'text', onTap: () => { this.pwdModalOpen = false; } })
          DmButton({ text: '确认修改', type: 'primary', loading: this.saving, onTap: () => { this.doChangePassword(); } })
        }
        .width('100%').justifyContent(FlexAlign.Center)
      }
      .width('80%')
      .padding(22)
      .backgroundColor(Theme.BG_CARD)
      .borderRadius(Theme.RADIUS_LG)
      .shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }

  @Builder
  ServerDialog() {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)').onClick(() => { this.serverDialogOpen = false; })
      Column({ space: 14 }) {
        Text('服务器设置').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        Text('请输入 HTTPS 服务器地址，例如 https://192.168.1.5:8000').fontSize(12).fontColor(Theme.TEXT_MUTED)
        TextInput({ text: this.serverInput, placeholder: 'https://192.168.1.5:8000' })
          .width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
          .onChange((v: string) => { this.serverInput = v; })
        Text('自签名证书首次连接按指纹确认后记住（TOFU）。').fontSize(11.5).fontColor(Theme.TEXT_MUTED)
        Row({ space: 12 }) {
          DmButton({ text: '取消', type: 'text', onTap: () => { this.serverDialogOpen = false; } })
          DmButton({ text: '保存并连接', type: 'primary', onTap: () => { this.onNavigate(this.currentPage); this.serverDialogOpen = false; } })
        }
        .width('100%').justifyContent(FlexAlign.Center)
      }
      .width('82%')
      .padding(22)
      .backgroundColor(Theme.BG_CARD)
      .borderRadius(Theme.RADIUS_LG)
      .shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }
}
