/**
 * 密码历史 — 与前端 PasswordHistory.tsx 对齐
 * 改密记录列表、按设备/日期筛选、旧密码按需解密
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, PageHeader, PaginationBar, CenterLoader } from '../components/base';
import { ToastUtil } from '../components/dialog';
import { listPasswordHistory, listDevices, revealHistoryPassword } from '../net/api';
import { getErrorMessage, formatDateTime, copyText } from '../common/utils';
import { canRevealSecrets } from '../common/constants';
import type { PasswordHistoryResponse, DeviceListItem } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

interface DeviceOption {
  id: number;
  name: string;
}

interface RevealedSecret {
  value: string;
  visible: boolean;
  timer: number;
}

@Component
export struct PasswordHistoryPage {
  @State data: PasswordHistoryResponse[] = [];
  @State loading: boolean = false;
  @State devices: DeviceOption[] = [];
  @State deviceId: number = 0;
  @State startDate: string = '';
  @State endDate: string = '';
  @State page: number = 1;
  @State pageSize: number = 15;
  @State total: number = 0;
  @State revealed: Map<number, RevealedSecret> = new Map<number, RevealedSecret>();
  @Prop role: string = 'viewer';
  onNavigate: (p: PageKey) => void = () => {};

  setRole(r: string): void {
    this.role = r;
  }

  private canReveal(): boolean {
    return canRevealSecrets(this.role);
  }

  private buildParams(): Record<string, string | number | undefined> {
    const p: Record<string, string | number | undefined> = { 'page': this.page, 'page_size': this.pageSize };
    if (this.deviceId) p.device_id = this.deviceId;
    if (this.startDate) p.start_date = this.startDate + ' 00:00:00';
    if (this.endDate) p.end_date = this.endDate + ' 23:59:59';
    return p;
  }

  async fetchHistory(): Promise<void> {
    this.loading = true;
    try {
      const res = await listPasswordHistory(this.buildParams());
      this.data = res.items;
      this.total = res.total;
      this.revealed.clear();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '获取密码历史失败'));
    } finally {
      this.loading = false;
    }
  }

  aboutToAppear(): void {
    this.fetchHistory();
    this.fetchDevices();
  }

  private async fetchDevices(): Promise<void> {
    try {
      const res = await listDevices({ 'page_size': 200 });
      this.devices = res.items.map((d: DeviceListItem): DeviceOption => { return { id: d.id, name: d.name }; });
    } catch (e) {
      // 忽略
    }
  }

  private onPageChange(p: number, ps: number): void {
    if (ps !== this.pageSize) { this.pageSize = ps; this.page = 1; } else { this.page = p; }
    this.fetchHistory();
  }

  private resetFilters(): void {
    this.deviceId = 0;
    this.startDate = '';
    this.endDate = '';
    this.page = 1;
    this.fetchHistory();
  }

  private isRevealed(id: number): boolean {
    const r = this.revealed.get(id);
    return r !== undefined && r.visible;
  }

  private pwdValue(id: number): string {
    const r = this.revealed.get(id);
    return r?.value || '';
  }

  private async togglePassword(id: number): Promise<void> {
    if (!this.canReveal()) {
      ToastUtil.error('当前账号没有查看设备密码的权限');
      return;
    }
    const existing = this.revealed.get(id);
    if (existing && existing.visible) {
      this.revealed.set(id, { value: existing.value, visible: false, timer: existing.timer });
      this.revealed = new Map(this.revealed);
      return;
    }
    try {
      const pwd = await revealHistoryPassword(id);
      const timer = setTimeout(() => { this.expire(id); }, 30000);
      this.revealed.set(id, { value: pwd, visible: true, timer });
      this.revealed = new Map(this.revealed);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '无权查看历史密码或密码读取失败'));
    }
  }

  private expire(id: number): void {
    const existing = this.revealed.get(id);
    if (existing) {
      this.revealed.set(id, { value: '', visible: false, timer: -1 });
      this.revealed = new Map(this.revealed);
    }
  }

  private async copyPassword(id: number): Promise<void> {
    if (!this.canReveal()) { ToastUtil.error('当前账号没有查看设备密码的权限'); return; }
    const existing = this.revealed.get(id);
    let pwd = existing?.value || '';
    if (!pwd) {
      try { pwd = await revealHistoryPassword(id); } catch (e) { ToastUtil.error('复制失败'); return; }
    }
    const ok = await copyText(pwd);
    if (ok) ToastUtil.success('旧密码已复制（30 秒后自动隐藏）'); else ToastUtil.error('复制失败');
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({ icon: '🕐', title: '密码修改历史', subtitle: `共 ${this.total} 条改密记录 · 密码加密留档，按权限单独查看` })

      // 筛选
      Row({ space: 8 }) {
        Select([])
        DmButton({ text: this.deviceId ? '已选设备' : '筛选设备', type: 'text', btnSize: 'sm' })
        TextInput({ text: this.startDate, placeholder: '开始日期' }).width(130).height(36).fontSize(12).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.startDate = v; })
        Text('~').fontSize(12)
        TextInput({ text: this.endDate, placeholder: '结束日期' }).width(130).height(36).fontSize(12).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.endDate = v; })
        DmButton({ text: '筛选', type: 'primary', btnSize: 'sm', onTap: () => { this.page = 1; this.fetchHistory(); } })
        DmButton({ text: '重置', type: 'text', btnSize: 'sm', onTap: () => { this.resetFilters(); } })
      }
      .width('100%').padding(12).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      if (this.loading) {
        CenterLoader()
      } else if (this.data.length === 0) {
        EmptyState({ icon: '🕐', title: '暂无密码修改记录', desc: '设备密码被修改后，这里会保留变更时间、操作人与旧密码' })
      } else {
        // 表头
        Row() {
          Text('变更时间').fontSize(11).fontColor(Theme.TEXT_MUTED).width(150)
          Text('设备').fontSize(11).fontColor(Theme.TEXT_MUTED).layoutWeight(1)
          Text('账号').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
          Text('旧密码').fontSize(11).fontColor(Theme.TEXT_MUTED).width(160)
          Text('操作人').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
          Text('原因').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
        }
        .width('100%').padding({ top: 8, bottom: 8, left: 12, right: 12 }).backgroundColor('#f8fafc').borderRadius(Theme.RADIUS_SM)
        ForEach(this.data, (r: PasswordHistoryResponse) => {
          Column() {
            Row() {
              Text(formatDateTime(r.changed_at, true)).fontSize(11.5).fontColor(Theme.TEXT_SUB).width(150)
              Row({ space: 6 }) {
                Text('🖥️').fontSize(12)
                Text(r.device_name).fontSize(12.5).fontColor(Theme.TEXT).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.layoutWeight(1)
              Row() {
                DmTag({ text: r.account_name, color: '#6366f1' })
              }
              .width(100)
              Row({ space: 4 }) {
                Text(this.isRevealed(r.id) ? this.pwdValue(r.id) : '••••••••').fontSize(11.5).fontColor(Theme.TEXT).fontFamily('monospace').padding('2px 6px').borderRadius(6).backgroundColor('#f1f5f9')
                DmButton({ text: this.isRevealed(r.id) ? '隐藏' : '显示', type: 'text', btnSize: 'sm', disabled: !this.canReveal(), onTap: () => { this.togglePassword(r.id); } })
                DmButton({ text: '复制', type: 'text', btnSize: 'sm', disabled: !this.canReveal(), onTap: () => { this.copyPassword(r.id); } })
              }.width(160)
              Text(r.changed_by_name).fontSize(12).fontColor(Theme.TEXT_SUB).width(100)
              Row() {
                DmTag({ text: r.reason || '-', color: '#f59e0b' })
              }
              .width(100)
            }
            .width('100%').padding(10).border({ width: { bottom: 1 }, color: Theme.LINE })
          }
        })
        PaginationBar({ page: this.page, pageSize: this.pageSize, total: this.total, onPageChange: (p, ps) => { this.onPageChange(p, ps); } })
      }
    }
    .width('100%')
  }
}
