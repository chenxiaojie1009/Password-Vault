/**
 * 备份与还原 — 与前端 BackupRestore.tsx 对齐
 * 手动备份/还原、历史备份列表、下载/还原
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, PageHeader, CenterLoader } from '../components/base';
import { ConfirmDialog, InputDialog } from '../components/dialog';
import { ToastUtil } from '../components/dialog';
import { listBackups, createBackup, downloadBackup, restoreBackup, uploadRestore } from '../net/api';
import { saveToSandbox } from '../common/fileutil';
import { picker } from '@kit.CoreFileKit';
import type { BackupInfo } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

@Component
export struct BackupRestorePage {
  @State backups: BackupInfo[] = [];
  @State loading: boolean = false;
  @State restoreOpen: boolean = false;
  @State restoreName: string = '';
  @State uploadOpen: boolean = false;
  @State uploadName: string = '';
  @State uploadPath: string = '';
  onNavigate: (p: PageKey) => void = () => {};

  aboutToAppear(): void {
    this.fetchBackups();
  }

  private async fetchBackups(): Promise<void> {
    this.loading = true;
    try {
      this.backups = await listBackups();
    } catch (e) {
      ToastUtil.error('获取备份列表失败');
    } finally {
      this.loading = false;
    }
  }

  private async doCreate(): Promise<void> {
    try {
      await createBackup();
      ToastUtil.success('备份完成');
      this.fetchBackups();
    } catch (e) {
      ToastUtil.error('备份失败');
    }
  }

  private doRestore(name: string): void {
    this.restoreName = name;
    this.restoreOpen = true;
  }

  private async confirmRestore(): Promise<void> {
    try {
      await restoreBackup(this.restoreName);
      ToastUtil.success('已还原，请手动重启服务');
      this.restoreOpen = false;
    } catch (e) {
      ToastUtil.error('还原失败');
    }
  }

  private async doDownload(name: string): Promise<void> {
    try {
      const res = await downloadBackup(name);
      const path = saveToSandbox(res.data, res.filename);
      ToastUtil.success(`已保存到 ${path}`);
    } catch (e) {
      ToastUtil.error('下载失败');
    }
  }

  private async doUpload(): Promise<void> {
    if (!this.uploadName) { ToastUtil.error('请选择文件'); return; }
    try {
      await uploadRestore(this.uploadName, this.uploadPath);
      ToastUtil.success('已还原，请手动重启服务');
      this.uploadOpen = false;
      this.fetchBackups();
    } catch (e) {
      ToastUtil.error('还原失败');
    }
  }

  private async pickFile(): Promise<void> {
    try {
      const docPicker = new picker.DocumentViewPicker();
      const uris = await docPicker.select({ maxSelectNumber: 1 });
      if (uris && uris.length > 0) {
        this.uploadName = uris[0];
        this.uploadPath = uris[0];
      }
    } catch (e) {
      // 用户取消
    }
  }

  private fmtSize(bytes: number): string {
    return (bytes / 1024).toFixed(1) + ' KB';
  }

  private fmtTime(v: string): string {
    const s = v.replace('backup_', '').replace('.db', '');
    if (s.length < 15) return s;
    return `${s.slice(0,4)}-${s.slice(4,6)}-${s.slice(6,8)} ${s.slice(9,11)}:${s.slice(11,13)}:${s.slice(13,15)}`;
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({ icon: '💾', title: '备份与还原', subtitle: '数据备份、历史版本管理与一键回滚' })

      // 说明卡片
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Text('🗄️').fontSize(16)
          Column() {
            Text('手动备份').fontSize(13.5).fontWeight(FontWeight.Medium)
            Text('点击「立即备份」将当前全部数据保存为备份文件').fontSize(12).fontColor(Theme.TEXT_SUB)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
        Row({ space: 10 }) {
          Text('📤').fontSize(16)
          Column() {
            Text('手动还原').fontSize(13.5).fontWeight(FontWeight.Medium)
            Text('上传 .db 备份文件，还原前会自动备份当前数据').fontSize(12).fontColor(Theme.TEXT_SUB)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
        Row({ space: 10 }) {
          Text('⏰').fontSize(16)
          Column() {
            Text('自动备份').fontSize(13.5).fontWeight(FontWeight.Medium)
            Text('每天凌晨 2:00 自动执行，保留最近 30 份').fontSize(12).fontColor(Theme.TEXT_SUB)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%').padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      // 操作栏
      Row({ space: 10 }) {
        DmButton({ text: '立即备份', type: 'primary', onTap: () => { this.doCreate(); } })
        DmButton({ text: '上传还原', onTap: () => { this.uploadOpen = true; } })
        Text('自动备份：每天凌晨 2:00 · 保留 30 份').fontSize(12).fontColor(Theme.TEXT_MUTED).layoutWeight(1)
      }
      .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      // 历史备份
      Column({ space: 10 }) {
        Row() {
          Text('历史备份').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).layoutWeight(1)
          DmButton({ text: '刷新', type: 'text', btnSize: 'sm', onTap: () => { this.fetchBackups(); } })
        }
        if (this.loading) {
          CenterLoader()
        } else if (this.backups.length === 0) {
          EmptyState({ icon: '🗄️', title: '暂无备份记录', desc: '点击「立即备份」创建第一份备份，或等待每天凌晨的自动备份', actionText: '立即备份', onAction: () => { this.doCreate(); } })
        } else {
          Row() {
            Text('备份文件').fontSize(11).fontColor(Theme.TEXT_MUTED).layoutWeight(1)
            Text('大小').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
            Text('备份时间').fontSize(11).fontColor(Theme.TEXT_MUTED).width(160)
            Text('操作').fontSize(11).fontColor(Theme.TEXT_MUTED).width(120)
          }
          .width('100%').padding({ top: 8, bottom: 8, left: 12, right: 12 }).backgroundColor('#f8fafc').borderRadius(Theme.RADIUS_SM)
          ForEach(this.backups, (b: BackupInfo) => {
            Row() {
              Row({ space: 10 }) {
                Text('🗄️').fontSize(14).width(32).height(32).textAlign(TextAlign.Center).borderRadius(10).linearGradient({ angle: 135, colors: [['#10b981', 0], ['#3b82f6', 1]] })
                Text(b.filename).fontSize(12.5).fontColor(Theme.TEXT).fontFamily('monospace').layoutWeight(1)
              }.layoutWeight(1)
              Row() {
                DmTag({ text: this.fmtSize(b.size_bytes), color: '#06b6d4' })
              }
              .width(100)
              Text(this.fmtTime(b.created_at)).fontSize(11.5).fontColor(Theme.TEXT_SUB).width(160)
              Row({ space: 4 }) {
                DmButton({ text: '还原', type: 'text', btnSize: 'sm', onTap: () => { this.doRestore(b.filename); } })
                DmButton({ text: '下载', type: 'text', btnSize: 'sm', onTap: () => { this.doDownload(b.filename); } })
              }.width(120)
            }
            .width('100%').padding(12).border({ width: { bottom: 1 }, color: Theme.LINE })
          })
        }
      }
      .width('100%').padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      ConfirmDialog({ visible: this.restoreOpen, title: '还原备份', message: `确定还原此备份？当前数据将先自动备份\n${this.restoreName}`, confirmText: '确认还原', onConfirm: () => { this.confirmRestore(); }, onCancel: () => { this.restoreOpen = false; } })
      InputDialog({ visible: this.uploadOpen, title: '上传还原', placeholder: '输入文件名', value: this.uploadName, confirmText: '还原', onConfirm: (v: string) => { this.uploadName = v; this.doUpload(); }, onCancel: () => { this.uploadOpen = false; } })
    }
    .width('100%')
  }
}
