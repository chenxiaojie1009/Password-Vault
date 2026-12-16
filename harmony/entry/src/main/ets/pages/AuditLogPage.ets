/**
 * 审计日志 — 与前端 AuditLog.tsx 对齐
 * 操作日志列表、按操作/用户/日期筛选、导出 CSV
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, PageHeader, PaginationBar, CenterLoader } from '../components/base';
import { ToastUtil } from '../components/dialog';
import { listAuditLogs, exportAuditLogs } from '../net/api';
import { getErrorMessage, formatDateTime } from '../common/utils';
import { saveToSandbox } from '../common/fileutil';
import { ACTION_LABELS, ACTION_COLORS } from '../common/constants';
import type { AuditLogResponse } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

@Component
export struct AuditLogPage {
  @State data: AuditLogResponse[] = [];
  @State loading: boolean = false;
  @State actionFilter: string = '';
  @State userInput: string = '';
  @State startDate: string = '';
  @State endDate: string = '';
  @State page: number = 1;
  @State pageSize: number = 15;
  @State total: number = 0;
  onNavigate: (p: PageKey) => void = () => {};

  private buildParams(): Record<string, string | number | undefined> {
    const p: Record<string, string | number | undefined> = { 'page': this.page, 'page_size': this.pageSize };
    if (this.actionFilter) p.action = this.actionFilter;
    if (this.userInput.trim()) p.username = this.userInput.trim();
    if (this.startDate) p.start_date = this.startDate + ' 00:00:00';
    if (this.endDate) p.end_date = this.endDate + ' 23:59:59';
    return p;
  }

  async fetchLogs(): Promise<void> {
    this.loading = true;
    try {
      const res = await listAuditLogs(this.buildParams());
      this.data = res.items;
      this.total = res.total;
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '获取审计日志失败'));
    } finally {
      this.loading = false;
    }
  }

  aboutToAppear(): void {
    this.fetchLogs();
  }

  private onPageChange(p: number, ps: number): void {
    if (ps !== this.pageSize) { this.pageSize = ps; this.page = 1; } else { this.page = p; }
    this.fetchLogs();
  }

  private resetFilters(): void {
    this.actionFilter = '';
    this.userInput = '';
    this.startDate = '';
    this.endDate = '';
    this.page = 1;
    this.fetchLogs();
  }

  private async doExport(): Promise<void> {
    try {
      const res = await exportAuditLogs(this.buildParams());
      const path = saveToSandbox(res.data, res.filename);
      ToastUtil.success(`已导出到 ${path}`);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '导出审计日志失败'));
    }
  }

  private actionLabel(a: string): string {
    return ACTION_LABELS[a] || a;
  }

  private actionColor(a: string): string {
    return ACTION_COLORS[a] || '#94a3b8';
  }

  @Builder
  headerExtra() {
    Row() {
      DmButton({ text: '导出 CSV', btnSize: 'sm', onTap: () => { this.doExport(); } })
    }
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({ icon: '📋', title: '操作日志审计', subtitle: `共 ${this.total} 条操作记录 · 登录、增删改、导出全程留痕`, extra: this.headerExtra })

      // 筛选
      Row({ space: 8 }) {
        TextInput({ text: this.userInput, placeholder: '搜索用户' }).layoutWeight(1).height(36).fontSize(12).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.userInput = v; })
        Select([])
        DmButton({ text: this.actionFilter ? '已选操作' : '操作类型', type: 'text', btnSize: 'sm' })
        TextInput({ text: this.startDate, placeholder: '开始日期' }).width(120).height(36).fontSize(12).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.startDate = v; })
        Text('~').fontSize(12)
        TextInput({ text: this.endDate, placeholder: '结束日期' }).width(120).height(36).fontSize(12).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.endDate = v; })
        DmButton({ text: '筛选', type: 'primary', btnSize: 'sm', onTap: () => { this.page = 1; this.fetchLogs(); } })
        DmButton({ text: '重置', type: 'text', btnSize: 'sm', onTap: () => { this.resetFilters(); } })
      }
      .width('100%').padding(12).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      if (this.loading) {
        CenterLoader()
      } else if (this.data.length === 0) {
        EmptyState({ icon: '📋', title: '暂无操作日志', desc: '调整筛选条件，或等待新的操作产生记录' })
      } else {
        Row() {
          Text('时间').fontSize(11).fontColor(Theme.TEXT_MUTED).width(150)
          Text('用户').fontSize(11).fontColor(Theme.TEXT_MUTED).width(120)
          Text('操作').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
          Text('对象').fontSize(11).fontColor(Theme.TEXT_MUTED).width(80)
          Text('详情').fontSize(11).fontColor(Theme.TEXT_MUTED).layoutWeight(1)
          Text('IP').fontSize(11).fontColor(Theme.TEXT_MUTED).width(120)
        }
        .width('100%').padding({ top: 8, bottom: 8, left: 12, right: 12 }).backgroundColor('#f8fafc').borderRadius(Theme.RADIUS_SM)
        ForEach(this.data, (l: AuditLogResponse) => {
          Row() {
            Text(formatDateTime(l.created_at, true)).fontSize(11).fontColor(Theme.TEXT_SUB).width(150)
            Text(l.username || '-').fontSize(12).fontColor(Theme.TEXT).width(120)
            Row() {
              DmTag({ text: this.actionLabel(l.action), color: this.actionColor(l.action) })
            }
            .width(100)
            Text(l.target_type || '-').fontSize(11.5).fontColor(Theme.TEXT_SUB).width(80)
            Text(l.detail).fontSize(11.5).fontColor(Theme.TEXT_SUB).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(l.ip_address || '-').fontSize(11).fontColor(Theme.TEXT_MUTED).width(120)
          }
          .width('100%').padding(10).border({ width: { bottom: 1 }, color: Theme.LINE })
        })
        PaginationBar({ page: this.page, pageSize: this.pageSize, total: this.total, onPageChange: (p, ps) => { this.onPageChange(p, ps); } })
      }
    }
    .width('100%')
  }
}
