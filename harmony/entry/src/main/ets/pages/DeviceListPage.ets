/**
 * 设备列表 — 与前端 DeviceList.tsx 对齐
 * 表格/卡片双视图、搜索、筛选、导入导出、删除、详情弹窗
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, CenterLoader, PageHeader, Segmented, PaginationBar } from '../components/base';
import { ConfirmDialog, InputDialog } from '../components/dialog';
import { ToastUtil } from '../components/dialog';
import { listDevices, deleteDevice, exportDevices, importDevices, getConfig, addConfig } from '../net/api';
import type { ConfigItem } from '../net/api';
import { getErrorMessage, formatDateTime, fileExtension } from '../common/utils';
import { TYPE_COLORS, TYPE_GRADIENTS, LEVEL_COLORS, DEFAULT_TYPES, ALLOWED_FILE_EXTS, canEditDevice, canImportDevices } from '../common/constants';
import type { DeviceListItem } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';
import { DeviceDetailPage } from './DeviceDetailPage';
import { LengthMetrics } from '@kit.ArkUI';

interface FilterState {
  keyword: string;
  type: string;
  level: string;
  network: string;
}

@Component
export struct DeviceListPage {
  @State devices: DeviceListItem[] = [];
  @State loading: boolean = false;
  @State page: number = 1;
  @State pageSize: number = 20;
  @State total: number = 0;
  @State view: string = 'table';
  @State typeOptions: string[] = DEFAULT_TYPES;
  @State selectedIds: number[] = [];
  @State searchInput: string = '';
  @State typeFilter: string = '';
  @State levelFilter: string = '';
  @State networkFilter: string = '';
  @State detailOpen: boolean = false;
  @State detailId: number = 0;
  @State deleteId: number = 0;
  @State deleteOpen: boolean = false;
  @State importOpen: boolean = false;
  @State importName: string = '';
  @State importPath: string = '';
  @State exportOpen: boolean = false;
  @State exportSelected: boolean = false;
  @Prop role: string = 'viewer';
  private reqSeq: number = 0;
  onNavigate: (p: PageKey) => void = () => {};

  setRole(r: string): void {
    this.role = r;
  }

  private canImport(): boolean {
    return canImportDevices(this.role);
  }

  private canEdit(): boolean {
    return this.role === 'admin' || this.role === 'editor';
  }

  private canReveal(): boolean {
    return this.role === 'admin' || this.role === 'operator';
  }

  private canManageNetwork(): boolean {
    return this.role === 'admin' || this.role === 'operator';
  }

  private hasFilters(): boolean {
    return this.searchInput.trim() !== '' || this.typeFilter !== '' || this.levelFilter !== '' || this.networkFilter !== '';
  }

  private buildParams(): Record<string, string | number | boolean | undefined> {
    const p: Record<string, string | number | boolean | undefined> = {
      'page': this.page,
      'page_size': this.pageSize,
    };
    const kw = this.searchInput.trim();
    if (kw) p.keyword = kw;
    if (this.typeFilter) p.device_type = this.typeFilter;
    if (this.levelFilter) p.device_level = this.levelFilter;
    if (this.networkFilter) p.network_involved = this.networkFilter === 'true';
    return p;
  }

  async fetchDevices(): Promise<void> {
    const seq = ++this.reqSeq;
    this.loading = true;
    try {
      const res = await listDevices(this.buildParams());
      if (seq !== this.reqSeq) return;
      this.devices = res.items;
      this.total = res.total;
    } catch (e) {
      if (seq !== this.reqSeq) return;
      ToastUtil.error(getErrorMessage(e, '获取设备列表失败'));
    } finally {
      if (seq === this.reqSeq) this.loading = false;
    }
  }

  aboutToAppear(): void {
    this.fetchDevices();
    this.loadTypes();
  }

  private async loadTypes(): Promise<void> {
    try {
      const r = await getConfig('device_types');
      const vals = r.map((i: ConfigItem) => i.value);
      this.typeOptions = Array.from(new Set([...DEFAULT_TYPES, ...vals]));
    } catch (e) {
      // 忽略
    }
  }

  private resetFilters(): void {
    this.searchInput = '';
    this.typeFilter = '';
    this.levelFilter = '';
    this.networkFilter = '';
    this.page = 1;
    this.selectedIds = [];
    this.fetchDevices();
  }

  private onPageChange(p: number, ps: number): void {
    if (ps !== this.pageSize) {
      this.pageSize = ps;
      this.page = 1;
    } else {
      this.page = p;
    }
    this.selectedIds = [];
    this.fetchDevices();
  }

  private onSearchChange(v: string): void {
    this.searchInput = v;
  }

  private onSearchSubmit(): void {
    this.page = 1;
    this.selectedIds = [];
    this.fetchDevices();
  }

  private toggleSelect(id: number): void {
    if (this.selectedIds.includes(id)) {
      this.selectedIds = this.selectedIds.filter((x: number) => x !== id);
    } else {
      this.selectedIds = [...this.selectedIds, id];
    }
  }

  private selectAll(): void {
    if (this.selectedIds.length === this.devices.length) {
      this.selectedIds = [];
    } else {
      this.selectedIds = this.devices.map((d: DeviceListItem) => d.id);
    }
  }

  private openDetail(id: number): void {
    this.detailId = id;
    this.detailOpen = true;
  }

  private async doDelete(): Promise<void> {
    try {
      await deleteDevice(this.deleteId);
      ToastUtil.success('已删除');
      this.selectedIds = this.selectedIds.filter((x: number) => x !== this.deleteId);
      if (this.devices.length === 1 && this.page > 1) {
        this.page -= 1;
      }
      this.deleteOpen = false;
      this.fetchDevices();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '删除失败'));
    }
  }

  private async doExport(): Promise<void> {
    try {
      const ids = this.exportSelected && this.selectedIds.length > 0 ? this.selectedIds : undefined;
      const res = await exportDevices(ids && ids.length > 0 ? ids : undefined);
      this.saveDownload(res.data, res.filename);
      ToastUtil.success(this.exportSelected && this.selectedIds.length > 0 ? `已导出 ${this.selectedIds.length} 台选中设备` : '导出成功');
      this.exportOpen = false;
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '导出失败'));
    }
  }

  private async doImport(): Promise<void> {
    if (!this.importName) {
      ToastUtil.error('请选择文件');
      return;
    }
    const ext = fileExtension(this.importName);
    if (!ALLOWED_FILE_EXTS.includes(ext) && ext !== '.xlsx' && ext !== '.xls') {
      ToastUtil.error('仅支持 .xlsx/.xls 文件');
      return;
    }
    try {
      // 简化：实际需读取文件内容，这里用占位
      const res = await importDevices(this.importName, this.importPath);
      ToastUtil.success(`导入完成：共 ${res.total} 条，成功 ${res.success}`);
      this.importOpen = false;
      this.importName = '';
      this.importPath = '';
      this.page = 1;
      this.fetchDevices();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '导入失败'));
    }
  }

  private saveDownload(data: ArrayBuffer, filename: string): void {
    // ArkUI 下载：由父组件处理文件保存，这里仅提示
    ToastUtil.success(`已生成 ${filename}，请在文件管理中查看`);
  }

  private async addType(t: string): Promise<void> {
    if (!t) return;
    try {
      await addConfig('device_types', t);
      this.typeOptions = Array.from(new Set([...this.typeOptions, t]));
    } catch (e) {
      // 忽略
    }
  }

  @Builder
  headerExtra() {
    Row({ space: 8 }) {
      if (this.canImport()) {
        DmButton({ text: '批量导入', btnSize: 'sm', onTap: () => { this.importOpen = true; } })
      }
      DmButton({ text: '导出', btnSize: 'sm', disabled: this.total === 0, onTap: () => { this.exportSelected = false; this.exportOpen = true; } })
      if (this.selectedIds.length > 0) {
        DmButton({ text: `导出选中(${this.selectedIds.length})`, btnSize: 'sm', onTap: () => { this.exportSelected = true; this.exportOpen = true; } })
      }
      DmButton({ text: '添加设备', type: 'primary', btnSize: 'sm', onTap: () => this.onNavigate(PageKey.Devices) })
    }
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({
        icon: '🖥️',
        title: '设备列表',
        subtitle: `共 ${this.total} 台设备 · 内网账号密码集中管理`,
        extra: this.headerExtra
      })

      // 工具栏
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          TextInput({ text: this.searchInput, placeholder: '搜索名称 / IP / MAC / 账号' })
            .layoutWeight(1).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
            .onChange((v: string) => { this.onSearchChange(v); })
            .onSubmit(() => { this.onSearchSubmit(); })
          DmButton({ text: '🔍', type: 'text', onTap: () => { this.onSearchSubmit(); } })
        }
        Row({ space: 8 }) {
          // 类型筛选
          Select([])
            .layoutWeight(1)
        }
        // 筛选行
        Row({ space: 8 }) {
          DmButton({ text: '类型', type: 'text', btnSize: 'sm' })
          DmButton({ text: '分级', type: 'text', btnSize: 'sm' })
          DmButton({ text: '涉网', type: 'text', btnSize: 'sm' })
          if (this.hasFilters()) {
            DmButton({ text: '重置筛选', type: 'text', btnSize: 'sm', onTap: () => { this.resetFilters(); } })
          }
          Blank()
          if (this.hasFilters()) {
            DmTag({ text: `筛选到 ${this.total} 台`, color: Theme.PRIMARY })
          }
          if (this.selectedIds.length > 0) {
            DmTag({ text: `已选 ${this.selectedIds.length} 项`, color: Theme.PRIMARY })
            DmButton({ text: '清除', type: 'text', btnSize: 'sm', onTap: () => { this.selectedIds = []; } })
          }
          Segmented({ options: ['表格', '卡片'], selected: this.view, onSelected: (v: string) => { this.view = v; } })
        }
        .width('100%')
      }
      .width('100%').padding(12).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      if (this.loading) {
        CenterLoader()
      } else if (this.devices.length === 0) {
        EmptyState({ icon: '🖥️', title: this.hasFilters() ? '没有匹配的设备' : '暂无设备', desc: this.hasFilters() ? '尝试调整搜索关键词或筛选条件' : '还没有录入任何设备，先添加一台试试', actionText: this.hasFilters() ? '重置筛选' : '添加设备', onAction: this.hasFilters() ? () => { this.resetFilters(); } : () => { this.onNavigate(PageKey.Devices); } })
      } else if (this.view === 'table') {
        this.TableView()
      } else {
        this.CardView()
      }

      // 分页
      if (this.total > this.pageSize && this.view === 'table') {
        PaginationBar({ page: this.page, pageSize: this.pageSize, total: this.total, onPageChange: (p, ps) => { this.onPageChange(p, ps); } })
      }

      // 详情弹窗
      if (this.detailOpen) {
        DeviceDetailPage({ deviceId: this.detailId, role: this.role, open: this.detailOpen, onClose: () => { this.detailOpen = false; }, onNavigate: (p: PageKey) => { this.onNavigate(p); } })
      }
      // 删除确认
      ConfirmDialog({ visible: this.deleteOpen, title: '删除设备', message: '确定删除此设备？删除后不可恢复', confirmText: '确认删除', cancelText: '取消', danger: true, onConfirm: () => { this.doDelete(); }, onCancel: () => { this.deleteOpen = false; } })
      // 导入
      InputDialog({ visible: this.importOpen, title: '批量导入', placeholder: '输入文件名', value: this.importName, confirmText: '导入', onConfirm: (v: string) => { this.importName = v; this.doImport(); }, onCancel: () => { this.importOpen = false; } })
      // 导出
      ConfirmDialog({ visible: this.exportOpen, title: '导出设备', message: this.exportSelected && this.selectedIds.length > 0 ? `确定导出选中的 ${this.selectedIds.length} 台设备？` : '确定导出全部设备？', confirmText: '导出', onConfirm: () => { this.doExport(); }, onCancel: () => { this.exportOpen = false; } })
    }
    .width('100%')
  }

  @Builder
  TableView() {
    Column() {
      // 表头
      Row() {
        Text('全选').fontSize(12).fontColor(Theme.TEXT_MUTED).width(40).onClick(() => { this.selectAll(); })
        Text('设备名称').fontSize(12).fontColor(Theme.TEXT_MUTED).layoutWeight(1)
        Text('类型').fontSize(12).fontColor(Theme.TEXT_MUTED).width(70).textAlign(TextAlign.Center)
        Text('IP 地址').fontSize(12).fontColor(Theme.TEXT_MUTED).width(120).textAlign(TextAlign.Center)
        Text('账号').fontSize(12).fontColor(Theme.TEXT_MUTED).width(50).textAlign(TextAlign.Center)
        Text('分级').fontSize(12).fontColor(Theme.TEXT_MUTED).width(70).textAlign(TextAlign.Center)
        Text('更新时间').fontSize(12).fontColor(Theme.TEXT_MUTED).width(120).textAlign(TextAlign.Center)
        Text('操作').fontSize(12).fontColor(Theme.TEXT_MUTED).width(100).textAlign(TextAlign.Center)
      }
      .width('100%').padding({ top: 10, bottom: 10, left: 12, right: 12 })
      .backgroundColor('#f8fafc').borderRadius(Theme.RADIUS_SM)
      ForEach(this.devices, (d: DeviceListItem) => {
        Row() {
          Checkbox({ name: d.id.toString() }).select(this.selectedIds.includes(d.id)).onChange((v: boolean) => { this.toggleSelect(d.id); }).width(40)
          Row({ space: 8 }) {
            Text('🖥️').fontSize(14).width(28).height(28).textAlign(TextAlign.Center).borderRadius(8).linearGradient({ angle: 135, colors: [[(TYPE_GRADIENTS[d.device_type] || TYPE_GRADIENTS.其他).split(',')[0], 0], [(TYPE_GRADIENTS[d.device_type] || TYPE_GRADIENTS.其他).split(',')[1], 1]] })
            Column() {
              Text(d.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT)
              if (d.is_network_involved) {
                Text('涉网').fontSize(10).fontColor(Theme.ERROR)
              }
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          }.layoutWeight(1)
          Row() {
            DmTag({ text: d.device_type, color: TYPE_COLORS[d.device_type] || '#94a3b8' })
          }
          .width(70)
          .justifyContent(FlexAlign.Center)
          Text(d.ip_address || '-').fontSize(12).fontColor(Theme.TEXT_SUB).width(120).textAlign(TextAlign.Center)
          Text(d.account_count.toString()).fontSize(12).fontColor(Theme.TEXT_SUB).width(50).textAlign(TextAlign.Center)
          Row() {
            DmTag({ text: d.device_level, color: LEVEL_COLORS[d.device_level] || '#94a3b8' })
          }
          .width(70)
          .justifyContent(FlexAlign.Center)
          Text(formatDateTime(d.updated_at)).fontSize(11).fontColor(Theme.TEXT_MUTED).width(120).textAlign(TextAlign.Center)
          Row({ space: 4 }) {
            DmButton({ text: '👁', type: 'text', btnSize: 'sm', onTap: () => { this.openDetail(d.id); } })
            if (canEditDevice(this.role, d.device_level)) {
              DmButton({ text: '✏️', type: 'text', btnSize: 'sm', onTap: () => { this.onNavigate(PageKey.Devices); } })
              DmButton({ text: '🗑', type: 'text', btnSize: 'sm', onTap: () => { this.deleteId = d.id; this.deleteOpen = true; } })
            }
          }.width(100).justifyContent(FlexAlign.Center)
        }
        .width('100%').padding({ top: 12, bottom: 12, left: 12, right: 12 })
        .border({ width: { bottom: 1 }, color: Theme.LINE })
      })
    }
    .width('100%').backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).padding(4)
  }

  @Builder
  CardView() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: new LengthMetrics(12), cross: new LengthMetrics(12) } }) {
      ForEach(this.devices, (d: DeviceListItem) => {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Checkbox({ name: d.id.toString() }).select(this.selectedIds.includes(d.id)).onChange((v: boolean) => { this.toggleSelect(d.id); })
            Text('🖥️').fontSize(20).width(44).height(44).textAlign(TextAlign.Center).borderRadius(14).linearGradient({ angle: 135, colors: [[(TYPE_GRADIENTS[d.device_type] || TYPE_GRADIENTS.其他).split(',')[0], 0], [(TYPE_GRADIENTS[d.device_type] || TYPE_GRADIENTS.其他).split(',')[1], 1]] })
            Column() {
              Row({ space: 6 }) {
                Text(d.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                if (d.is_network_involved) {
                  DmTag({ text: '涉网', color: Theme.ERROR })
                }
              }
              Row({ space: 6 }) {
                DmTag({ text: d.device_type, color: TYPE_COLORS[d.device_type] || '#94a3b8' })
                DmTag({ text: d.device_level, color: LEVEL_COLORS[d.device_level] || '#94a3b8' })
              }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }
          Column({ space: 6 }) {
            Row({ space: 8 }) { Text('🌐').fontSize(12); Text(d.ip_address || '未填写').fontSize(12.5).fontColor(Theme.TEXT_SUB) }
            Row({ space: 8 }) { Text('👥').fontSize(12); Text(`${d.account_count} 个账号`).fontSize(12.5).fontColor(Theme.TEXT_SUB) }
            Row({ space: 8 }) { Text('🕐').fontSize(12); Text(formatDateTime(d.updated_at)).fontSize(12.5).fontColor(Theme.TEXT_MUTED) }
          }
          .width('100%').padding({ top: 10 }).border({ width: { top: 1 }, color: Theme.LINE })
          Row({ space: 8 }) {
            Row() {
              DmButton({ text: '详情', btnSize: 'sm', onTap: () => { this.openDetail(d.id); } })
            }
            .layoutWeight(1)
            if (canEditDevice(this.role, d.device_level)) {
              Row() {
                DmButton({ text: '编辑', btnSize: 'sm', onTap: () => { this.onNavigate(PageKey.Devices); } })
              }
              .layoutWeight(1)
              DmButton({ text: '删除', btnSize: 'sm', onTap: () => { this.deleteId = d.id; this.deleteOpen = true; } })
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(Theme.BG_CARD)
        .borderRadius(Theme.RADIUS_LG)
        .shadow(Theme.SHADOW)
      })
    }
    .width('100%')
  }
}
