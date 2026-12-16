/**
 * 设备详情弹窗 — 与前端 DeviceModal.tsx 对齐
 * 设备信息、IP/MAC 列表、账号密码（按需解密 30 秒自动隐藏）、附件下载
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, CenterLoader } from '../components/base';
import { ToastUtil } from '../components/dialog';
import { getDevice, listDeviceFiles, deleteFile, downloadFile, revealAccountPassword } from '../net/api';
import { getErrorMessage, formatDateTime, formatSize, copyText as copyTextUtil } from '../common/utils';
import { saveToSandbox } from '../common/fileutil';
import { TYPE_COLORS, LEVEL_COLORS, canEditDevice, SECRET_AUTO_HIDE_MS } from '../common/constants';
import { evaluatePasswordStrength } from '../common/password';
import type { DeviceDetail, DeviceAccountResponse, DeviceFileResponse, IPResponse, MACResponse } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

interface AddressItem {
  id: number;
  address: string;
  label: string;
}

interface RevealedSecret {
  value: string;
  visible: boolean;
  timer: number;
}

@Component
export struct DeviceDetailPage {
  @Prop deviceId: number = 0;
  @Prop role: string = 'viewer';
  @Prop open: boolean = false;
  @State device: DeviceDetail | null = null;
  @State loading: boolean = false;
  @State files: DeviceFileResponse[] = [];
  @State revealed: Map<number, RevealedSecret> = new Map<number, RevealedSecret>();
  @State editMode: boolean = false;
  @State name: string = '';
  @State location: string = '';
  @State notes: string = '';
  @State level: string = '';
  @State network: boolean = false;
  @State type: string = '';
  onNavigate: (p: PageKey) => void = () => {};
  onClose: () => void = () => {};

  private canReveal(): boolean {
    return this.role === 'admin' || this.role === 'operator';
  }

  private canEdit(): boolean {
    if (!this.device) return false;
    return canEditDevice(this.role, this.device.device_level);
  }

  private canManageNetwork(): boolean {
    return this.role === 'admin' || this.role === 'operator';
  }

  aboutToAppear(): void {
    this.loadDetail();
  }

  private async loadDetail(): Promise<void> {
    if (!this.deviceId) return;
    this.loading = true;
    this.device = null;
    this.files = [];
    this.revealed.clear();
    try {
      const d: DeviceDetail = await getDevice(this.deviceId);
      this.device = d;
      this.name = d.name;
      this.location = d.location;
      this.notes = d.notes;
      this.level = d.device_level;
      this.network = d.is_network_involved;
      this.type = d.device_type;
      this.files = await listDeviceFiles(this.deviceId);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '加载设备详情失败'));
    } finally {
      this.loading = false;
    }
  }

  private async togglePassword(accountId: number): Promise<void> {
    if (!this.canReveal()) {
      ToastUtil.error('当前账号没有查看设备密码的权限');
      return;
    }
    const existing = this.revealed.get(accountId);
    if (existing && existing.visible) {
      // 隐藏
      this.revealed.set(accountId, { value: existing.value, visible: false, timer: existing.timer });
      this.revealed = new Map(this.revealed);
      return;
    }
    // 解密
    try {
      const pwd = await revealAccountPassword(accountId);
      const timer = setTimeout(() => {
        this.expire(accountId);
      }, SECRET_AUTO_HIDE_MS);
      this.revealed.set(accountId, { value: pwd, visible: true, timer });
      this.revealed = new Map(this.revealed);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '无权查看密码或密码读取失败'));
    }
  }

  private expire(accountId: number): void {
    const existing = this.revealed.get(accountId);
    if (existing) {
      this.revealed.set(accountId, { value: '', visible: false, timer: -1 });
      this.revealed = new Map(this.revealed);
    }
  }

  private async copyPassword(accountId: number): Promise<void> {
    if (!this.canReveal()) {
      ToastUtil.error('当前账号没有查看设备密码的权限');
      return;
    }
    const existing = this.revealed.get(accountId);
    let pwd = existing?.value || '';
    if (!pwd) {
      try {
        pwd = await revealAccountPassword(accountId);
      } catch (e) {
        ToastUtil.error('复制失败');
        return;
      }
    }
    const ok = await copyTextUtil(pwd);
    if (ok) {
      ToastUtil.success('密码已复制（30 秒后自动隐藏）');
    } else {
      ToastUtil.error('复制失败');
    }
  }

  private async copyAddress(addr: string): Promise<void> {
    const ok = await copyTextUtil(addr);
    if (ok) ToastUtil.success('已复制'); else ToastUtil.error('复制失败');
  }

  private async downloadFile(fileId: number, filename: string): Promise<void> {
    try {
      const res = await downloadFile(fileId);
      // 保存到沙箱
      const path = saveToSandbox(res.data, filename);
      ToastUtil.success(`已保存到 ${path}`);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '下载失败'));
    }
  }

  private strengthLabel(pwd: string): string {
    if (!pwd) return '';
    return evaluatePasswordStrength(pwd).label;
  }

  private strengthColor(pwd: string): string {
    if (!pwd) return '';
    return evaluatePasswordStrength(pwd).color;
  }

  private isRevealed(id: number): boolean {
    const r = this.revealed.get(id);
    return r !== undefined && r.visible;
  }

  private pwdValue(id: number): string {
    const r = this.revealed.get(id);
    return r?.value || '';
  }

  build() {
    if (this.open) {
      Stack() {
        Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.5)').onClick(() => { this.onClose(); })
        Column({ space: 0 }) {
          // 标题
          Row() {
            Text(this.device?.name || '设备详情').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).layoutWeight(1)
            if (this.device) {
              DmTag({ text: this.device.device_type, color: TYPE_COLORS[this.device.device_type] || '#94a3b8' })
              DmTag({ text: this.device.device_level, color: LEVEL_COLORS[this.device.device_level] || '#94a3b8' })
              if (this.device.is_network_involved) {
                DmTag({ text: '涉网', color: Theme.ERROR })
              }
            }
            DmButton({ text: '✕', type: 'text', onTap: () => { this.onClose(); } })
          }
          .width('100%').padding(16).border({ width: { bottom: 1 }, color: Theme.LINE })

          if (this.loading) {
            CenterLoader()
          } else if (!this.device) {
            EmptyState({ icon: '📋', title: '加载失败', desc: '' })
          } else {
            Scroll() {
              Column({ space: 14 }) {
                // 基本信息
                Column({ space: 8 }) {
                  Text('基本信息').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
                  Row() {
                    Text('设备名称').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
                    Text(this.device.name).fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
                  }
                  Row() {
                    Text('位置').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
                    Text(this.device.location || '-').fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
                  }
                  Row() {
                    Text('创建时间').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
                    Text(formatDateTime(this.device.created_at, true)).fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
                  }
                  Row() {
                    Text('更新时间').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
                    Text(formatDateTime(this.device.updated_at, true)).fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
                  }
                  Row() {
                    Text('账号数量').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
                    Text(`${this.device.accounts.length} 个`).fontSize(13).fontColor(Theme.PRIMARY).layoutWeight(1)
                  }
                  Row() {
                    Text('备注').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
                    Text(this.device.notes || '-').fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
                  }
                }
                .width('100%').padding(14).borderRadius(Theme.RADIUS_MD).backgroundColor('#f8fafc')

                // IP 地址
                this.AddressSection('IP 地址', this.device.ips.map((x: IPResponse): AddressItem => { return { id: x.id, address: x.address, label: x.label }; }), '🌐')
                // MAC 地址
                this.AddressSection('MAC 地址', this.device.macs.map((x: MACResponse): AddressItem => { return { id: x.id, address: x.address, label: x.label }; }), '💽')

                // 账号密码
                Text('账号密码').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
                if (this.canReveal()) {
                  Text('密码按需解密，显示后 30 秒自动隐藏并清除本地明文').fontSize(11.5).fontColor(Theme.TEXT_MUTED)
                } else {
                  Text('当前角色无权查看密码明文，可查看账号与备注信息').fontSize(11.5).fontColor(Theme.TEXT_MUTED)
                }
                ForEach(this.device.accounts, (a: DeviceAccountResponse) => {
                  Column({ space: 6 }) {
                    Row({ space: 8 }) {
                      Text(a.username.slice(0, 1).toUpperCase()).fontSize(12).fontColor('#fff').width(24).height(24).textAlign(TextAlign.Center).borderRadius(12).backgroundColor(Theme.PRIMARY)
                      Text(a.username).fontSize(13).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT).layoutWeight(1)
                      if (this.isRevealed(a.id) && this.pwdValue(a.id)) {
                        DmTag({ text: this.strengthLabel(this.pwdValue(a.id)), color: this.strengthColor(this.pwdValue(a.id)) })
                      }
                    }
                    Row({ space: 6 }) {
                      Text(this.isRevealed(a.id) ? this.pwdValue(a.id) : '••••••••')
                        .fontSize(13).fontColor(Theme.TEXT).fontFamily('monospace')
                        .padding('2px 8px').borderRadius(8).backgroundColor('#f1f5f9').layoutWeight(1)
                      DmButton({ text: this.isRevealed(a.id) ? '隐藏' : '显示', type: 'text', btnSize: 'sm', disabled: !this.canReveal(), onTap: () => { this.togglePassword(a.id); } })
                      DmButton({ text: '复制', type: 'text', btnSize: 'sm', disabled: !this.canReveal(), onTap: () => { this.copyPassword(a.id); } })
                    }
                    if (a.notes) {
                      Text(a.notes).fontSize(11.5).fontColor(Theme.TEXT_MUTED)
                    }
                  }
                  .width('100%').padding(12).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
                })

                // 附件
                Text('附件').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
                if (this.files.length === 0) {
                  Text('暂无附件').fontSize(12.5).fontColor(Theme.TEXT_MUTED)
                } else {
                  ForEach(this.files, (f: DeviceFileResponse) => {
                    Row({ space: 10 }) {
                      Text('📎').fontSize(14).width(30).height(30).textAlign(TextAlign.Center).borderRadius(9).linearGradient({ angle: 135, colors: [['#06b6d4', 0], ['#3b82f6', 1]] })
                      Column() {
                        Text(f.original_filename).fontSize(13).fontWeight(FontWeight.Medium)
                        Text(`${f.file_type.toUpperCase()} · ${formatSize(f.file_size)} · ${f.upload_by_name}`).fontSize(11).fontColor(Theme.TEXT_MUTED)
                      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                      DmButton({ text: '下载', type: 'text', btnSize: 'sm', onTap: () => { this.downloadFile(f.id, f.original_filename); } })
                    }
                    .width('100%').padding(10).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
                  })
                }

                // 底部操作
                if (this.canEdit()) {
                  Row({ space: 8 }) {
                    Row() {
                      DmButton({ text: '编辑设备', type: 'primary', onTap: () => { this.onClose(); this.onNavigate(PageKey.Devices); } })
                    }
                    .layoutWeight(1)
                    DmButton({ text: '关闭', onTap: () => { this.onClose(); } })
                  }
                  .width('100%')
                }
              }
              .width('100%').padding(16)
            }
            .layoutWeight(1)
          }
        }
        .width('85%')
        .height('100%')
        .backgroundColor(Theme.BG_CARD)
      }
      .width('100%').height('100%').position({ x: 0, y: 0 })
    }
  }

  @Builder
  AddressSection(title: string, items: AddressItem[], icon: string) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(icon).fontSize(12)
        Text(title).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
      }
      if (items.length === 0) {
        Text('暂无记录').fontSize(12.5).fontColor(Theme.TEXT_MUTED)
      } else {
        ForEach(items, (it: AddressItem) => {
          Row({ space: 8 }) {
            Text(it.address).fontSize(12.5).fontColor(Theme.TEXT).fontFamily('monospace').layoutWeight(1)
            if (it.label) {
              DmTag({ text: it.label, color: '#3b82f6' })
            }
            DmButton({ text: '复制', type: 'text', btnSize: 'sm', onTap: () => { this.copyAddress(it.address); } })
          }
          .width('100%').padding('4px 8px').borderRadius(8).backgroundColor('#f1f5f9')
        })
      }
    }
    .width('100%').padding(12).borderRadius(Theme.RADIUS_MD).backgroundColor('#f8fafc')
  }
}
