/**
 * 系统升级 — 与前端 SystemUpgrade.tsx 对齐
 * 升级信息、上传升级包、应用升级、取消
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, PageHeader, CenterLoader } from '../components/base';
import { ToastUtil, InputDialog } from '../components/dialog';
import { getUpgradeInfo, uploadUpgrade, applyUpgrade, cancelUpgrade } from '../net/api';
import { getErrorMessage } from '../common/utils';
import { picker } from '@kit.CoreFileKit';
import type { UpgradeInfo } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

@Component
export struct SystemUpgradePage {
  @State info: UpgradeInfo | null = null;
  @State loading: boolean = false;
  @State uploading: boolean = false;
  @State applying: boolean = false;
  @State applyDone: boolean = false;
  @State uploadOpen: boolean = false;
  @State uploadName: string = '';
  @State uploadPath: string = '';
  private pollTimer: number = -1;
  onNavigate: (p: PageKey) => void = () => {};

  aboutToAppear(): void {
    this.fetchInfo();
  }

  aboutToDisappear(): void {
    if (this.pollTimer >= 0) clearInterval(this.pollTimer);
  }

  private async fetchInfo(silent: boolean = false): Promise<void> {
    if (!silent) this.loading = true;
    try {
      this.info = await getUpgradeInfo();
    } catch (e) {
      if (!silent) ToastUtil.error('获取升级信息失败');
    } finally {
      if (!silent) this.loading = false;
    }
  }

  private async doUpload(): Promise<void> {
    if (!this.uploadName) { ToastUtil.error('请选择文件'); return; }
    this.uploading = true;
    try {
      const r = await uploadUpgrade(this.uploadName, this.uploadPath);
      ToastUtil.success(`升级包上传成功：v${r.version}`);
      this.uploadOpen = false;
      this.uploadName = '';
      this.uploadPath = '';
      this.fetchInfo(true);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '上传失败'));
    } finally {
      this.uploading = false;
    }
  }

  private async doApply(): Promise<void> {
    this.applying = true;
    this.applyDone = false;
    try {
      const r = await applyUpgrade();
      ToastUtil.success(r.message || '升级已开始');
      this.startPolling();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '升级启动失败'));
    } finally {
      this.applying = false;
    }
  }

  private startPolling(): void {
    let tries = 0;
    this.pollTimer = setInterval(() => {
      tries++;
      this.fetchInfo(true).then(() => {
        if (this.info && !this.info.applying) {
          if (this.pollTimer >= 0) { clearInterval(this.pollTimer); this.pollTimer = -1; }
          this.applying = false;
          this.applyDone = true;
        }
      });
      if (tries > 40) {
        if (this.pollTimer >= 0) { clearInterval(this.pollTimer); this.pollTimer = -1; }
        this.applying = false;
        ToastUtil.warning('等待超时，请手动刷新页面确认升级结果');
      }
    }, 5000);
  }

  private async doCancel(): Promise<void> {
    try {
      await cancelUpgrade();
      ToastUtil.success('已取消待升级包');
      this.fetchInfo(true);
    } catch (e) {
      ToastUtil.error('取消失败');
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

  private fmtSize(b: number): string {
    return (b / 1024 / 1024).toFixed(1) + ' MB';
  }

  @Builder
  headerExtra() {
    Row() {
      DmButton({ text: '刷新', btnSize: 'sm', onTap: () => { this.fetchInfo(); } })
    }
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({ icon: '🚀', title: '系统升级', subtitle: '上传升级包，自动备份数据并替换程序', extra: this.headerExtra })

      // 步骤说明
      Column({ space: 10 }) {
        Row({ space: 10 }) { Text('1').fontSize(16).fontColor('#fff').width(28).height(28).textAlign(TextAlign.Center).borderRadius(14).backgroundColor(Theme.PRIMARY); Text('上传升级包 — zip 内含新的 DeviceManager.exe 与 version.json').fontSize(13).fontColor(Theme.TEXT) }
        Row({ space: 10 }) { Text('2').fontSize(16).fontColor('#fff').width(28).height(28).textAlign(TextAlign.Center).borderRadius(14).backgroundColor(Theme.PRIMARY); Text('自动备份 — 升级前自动备份数据库与 uploads 附件目录').fontSize(13).fontColor(Theme.TEXT) }
        Row({ space: 10 }) { Text('3').fontSize(16).fontColor('#fff').width(28).height(28).textAlign(TextAlign.Center).borderRadius(14).backgroundColor(Theme.PRIMARY); Text('替换重启 — 替换程序文件后自动重启服务，旧程序留档').fontSize(13).fontColor(Theme.TEXT) }
        Row({ space: 10 }) { Text('4').fontSize(16).fontColor('#fff').width(28).height(28).textAlign(TextAlign.Center).borderRadius(14).backgroundColor(Theme.PRIMARY); Text('数据零丢失 — 数据库与附件原样保留，可随时回滚').fontSize(13).fontColor(Theme.TEXT) }
      }
      .width('100%').padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

      if (this.loading) {
        CenterLoader()
      } else {
        // 当前版本信息
        Column({ space: 12 }) {
          Text('当前版本').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
          Row() {
            Text('当前版本').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(100)
            DmTag({ text: 'v' + (this.info?.current_version || '-'), color: '#3b82f6' })
          }
          Row() {
            Text('运行环境').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(100)
            DmTag({ text: this.info?.frozen ? '独立程序 (EXE)' : '开发模式', color: this.info?.frozen ? '#10b981' : '#94a3b8' })
          }
          Row() {
            Text('升级状态').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(100)
            DmTag({ text: this.info?.applying ? '升级进行中' : '正常', color: this.info?.applying ? '#f59e0b' : '#94a3b8' })
          }
        }
        .width('100%').padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

        // 上传
        Column({ space: 12 }) {
          Text('上传升级包').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
          Text('升级包需包含：DeviceManager.exe（新版本程序）+ version.json（版本信息）').fontSize(12).fontColor(Theme.TEXT_MUTED)
          DmButton({ text: '选择升级包（.zip）', type: this.info?.staged ? 'text' : 'primary', onTap: () => { this.uploadOpen = true; } })
          if (this.info?.staged) {
            Text('已有待升级包，请先取消或直接升级').fontSize(12).fontColor(Theme.WARNING)
          }
        }
        .width('100%').padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

        // 待升级包
        if (this.info?.staged) {
          Column({ space: 12 }) {
            Text('待升级包已就绪').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#10b981')
            Row() {
              Text('新版本').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
              DmTag({ text: 'v' + this.info.staged.version, color: '#10b981' })
            }
            Row() {
              Text('大小').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
              Text(this.fmtSize(this.info.staged.size_bytes)).fontSize(13)
            }
            Row() {
              Text('上传时间').fontSize(12.5).fontColor(Theme.TEXT_MUTED).width(80)
              Text(this.info.staged.uploaded_at).fontSize(13)
            }
            if (this.info.staged.changelog) {
              Column() {
                Text('更新说明').fontSize(13).fontWeight(FontWeight.Medium).fontColor('#047857')
                Text(this.info.staged.changelog).fontSize(12.5).fontColor(Theme.TEXT_SUB).lineHeight(1.6)
              }.width('100%').padding(12).borderRadius(Theme.RADIUS_SM).backgroundColor('rgba(16,185,129,0.08)')
            }
            Row({ space: 10 }) {
              DmButton({ text: '立即升级', type: 'primary', loading: this.applying, onTap: () => { this.doApply(); } })
              DmButton({ text: '取消升级包', onTap: () => { this.doCancel(); } })
            }
          }
          .width('100%').padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW).border({ width: 1, color: 'rgba(16,185,129,0.45)' })
        }
      }

      // 升级中弹窗
      if (this.applying) {
        Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)')
        Column({ space: 12 }) {
          LoadingProgress().width(48).height(48).color(Theme.PRIMARY)
          Text('正在升级…').fontSize(16).fontWeight(FontWeight.Medium)
          Text('数据已自动备份，正在替换程序文件并重启服务\n请勿关闭页面').fontSize(12.5).fontColor(Theme.TEXT_SUB).textAlign(TextAlign.Center)
        }
        .width('70%').padding(24).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG)
      }
      // 升级完成
      if (this.applyDone) {
        Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)')
        Column({ space: 12 }) {
          Text('✓').fontSize(40).fontColor('#10b981')
          Text('升级完成').fontSize(16).fontWeight(FontWeight.Medium)
          Text(`服务已重启，当前版本 v${this.info?.current_version || '-'}`).fontSize(12.5).fontColor(Theme.TEXT_SUB)
          DmButton({ text: '刷新页面', type: 'primary', onTap: () => { this.applyDone = false; this.fetchInfo(); } })
        }
        .width('70%').padding(24).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG)
      }

      InputDialog({ visible: this.uploadOpen, title: '上传升级包', placeholder: '输入文件名', value: this.uploadName, confirmText: '上传', onConfirm: (v: string) => { this.uploadName = v; this.doUpload(); }, onCancel: () => { this.uploadOpen = false; } })
    }
    .width('100%')
  }
}
