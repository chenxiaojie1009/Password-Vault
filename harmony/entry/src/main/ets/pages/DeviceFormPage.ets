/**
 * 设备表单 — 与前端 DeviceForm.tsx 对齐
 * 添加/编辑设备：基本信息、IP/MAC 列表、账号密码、附件
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, PageHeader, CenterLoader } from '../components/base';
import { ConfirmDialog } from '../components/dialog';
import { ToastUtil } from '../components/dialog';
import { getDevice, createDevice, updateDevice, addAccount, updateAccountPassword, deleteAccount, listDeviceFiles, deleteFile, uploadDeviceFiles, getConfig, addConfig } from '../net/api';
import type { ConfigItem } from '../net/api';
import { getErrorMessage, formatSize, generatePassword, fileExtension, baseName } from '../common/utils';
import { picker } from '@kit.CoreFileKit';
import { DEFAULT_TYPES, ALL_LEVELS, ALLOWED_FILE_EXTS, ROLE_MAX_LEVEL } from '../common/constants';
import type { IPCreate, MACCreate, DeviceAccountCreate, DeviceCreate, DeviceUpdate, IPResponse, MACResponse, DeviceAccountResponse, DeviceFileResponse } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

interface IPRow { id: number; address: string; label: string; }
interface MACRow { id: number; address: string; label: string; }
interface AccountRow { id: number; username: string; password: string; notes: string; }
interface FileRow { id: number; name: string; path: string; size: number; }

@Component
export struct DeviceFormPage {
  @Prop editId: number = 0;
  @State isEdit: boolean = false;
  @State loading: boolean = false;
  @State saving: boolean = false;
  @State deviceTypes: string[] = DEFAULT_TYPES;
  @State name: string = '';
  @State type: string = '其他';
  @State level: string = '一级设备';
  @State location: string = '';
  @State notes: string = '';
  @State network: boolean = false;
  @State ips: IPRow[] = [{ id: 0, address: '', label: '' }];
  @State macs: MACRow[] = [{ id: 0, address: '', label: '' }];
  @State accounts: AccountRow[] = [{ id: 0, username: '', password: '', notes: '' }];
  @State existingFiles: DeviceFileResponse[] = [];
  @State pendingFiles: FileRow[] = [];
  @State deleteAccountId: number = 0;
  @State deleteFileId: number = 0;
  @State deleteAccountOpen: boolean = false;
  @State deleteFileOpen: boolean = false;
  @State newType: string = '';
  @Prop role: string = 'viewer';
  onNavigate: (p: PageKey) => void = () => {};
  onCancel: () => void = () => {};

  setRole(r: string): void {
    this.role = r;
  }

  private allowedLevels(): string[] {
    const max = ROLE_MAX_LEVEL[this.role] ?? 1;
    return ALL_LEVELS.filter((_: string, i: number) => i + 1 <= max);
  }

  aboutToAppear(): void {
    if (this.editId > 0) {
      this.isEdit = true;
      this.loadDevice();
    }
    this.loadTypes();
  }

  private async loadTypes(): Promise<void> {
    try {
      const r = await getConfig('device_types');
      const vals = r.map((i: ConfigItem) => i.value);
      this.deviceTypes = Array.from(new Set([...DEFAULT_TYPES, ...vals]));
    } catch (e) {
      // 忽略
    }
  }

  private async loadDevice(): Promise<void> {
    this.loading = true;
    try {
      const d = await getDevice(this.editId);
      this.name = d.name;
      this.type = d.device_type;
      this.level = d.device_level;
      this.location = d.location;
      this.notes = d.notes;
      this.network = d.is_network_involved;
      this.ips = d.ips.map((ip: IPResponse): IPRow => { return { id: ip.id, address: ip.address, label: ip.label }; });
      this.macs = d.macs.map((m: MACResponse): MACRow => { return { id: m.id, address: m.address, label: m.label }; });
      this.accounts = d.accounts.map((a: DeviceAccountResponse): AccountRow => { return { id: a.id, username: a.username, password: '', notes: a.notes }; });
      if (this.ips.length === 0) this.ips = [{ id: 0, address: '', label: '' }];
      if (this.macs.length === 0) this.macs = [{ id: 0, address: '', label: '' }];
      if (this.accounts.length === 0) this.accounts = [{ id: 0, username: '', password: '', notes: '' }];
      this.existingFiles = await listDeviceFiles(this.editId);
    } catch (e) {
      ToastUtil.error('加载设备失败');
    } finally {
      this.loading = false;
    }
  }

  private addIp(): void {
    this.ips = [...this.ips, { id: 0, address: '', label: '' }];
  }
  private removeIp(idx: number): void {
    this.ips = this.ips.filter((_: IPRow, i: number) => i !== idx);
  }
  private addMac(): void {
    this.macs = [...this.macs, { id: 0, address: '', label: '' }];
  }
  private removeMac(idx: number): void {
    this.macs = this.macs.filter((_: MACRow, i: number) => i !== idx);
  }
  private addAccount(): void {
    this.accounts = [...this.accounts, { id: 0, username: '', password: '', notes: '' }];
  }
  private removeAccount(idx: number): void {
    this.accounts = this.accounts.filter((_: AccountRow, i: number) => i !== idx);
  }
  private markAccountDelete(id: number): void {
    this.deleteAccountId = id;
    this.deleteAccountOpen = true;
  }
  private markFileDelete(id: number): void {
    this.deleteFileId = id;
    this.deleteFileOpen = true;
  }

  private genPassword(idx: number): void {
    const pwd = generatePassword();
    this.accounts = this.accounts.map((a: AccountRow, i: number): AccountRow => i === idx ? { id: a.id, username: a.username, password: pwd, notes: a.notes } : a);
  }

  private async doDeleteAccount(): Promise<void> {
    try {
      if (this.deleteAccountId > 0) {
        await deleteAccount(this.deleteAccountId);
        ToastUtil.success('账号已删除');
        await this.loadDevice();
      }
    } catch (e) {
      ToastUtil.error('删除失败');
    } finally {
      this.deleteAccountOpen = false;
    }
  }

  private async doDeleteFile(): Promise<void> {
    try {
      await deleteFile(this.deleteFileId);
      ToastUtil.success('文件已删除');
      this.existingFiles = this.existingFiles.filter((f: DeviceFileResponse) => f.id !== this.deleteFileId);
    } catch (e) {
      ToastUtil.error('删除文件失败');
    } finally {
      this.deleteFileOpen = false;
    }
  }

  private async pickFile(): Promise<void> {
    // ArkUI 文件选择器
    try {
      const docPicker = new picker.DocumentViewPicker();
      const uris = await docPicker.select({ maxSelectNumber: 1 });
      if (uris && uris.length > 0) {
        const uri = uris[0];
        const name = baseName(uri);
        const ext = fileExtension(name);
        if (!ALLOWED_FILE_EXTS.includes(ext)) {
          ToastUtil.error(`不支持的文件类型: ${ext}`);
          return;
        }
        this.pendingFiles = [...this.pendingFiles, { id: this.pendingFiles.length + 1, name, path: uri, size: 0 }];
      }
    } catch (e) {
      // 用户取消
    }
  }

  private removePending(idx: number): void {
    this.pendingFiles = this.pendingFiles.filter((_: FileRow, i: number) => i !== idx);
  }

  private buildPayload(): DeviceCreate {
    const ips: IPCreate[] = this.ips.filter((x: IPRow) => x.address.trim().length > 0).map((x: IPRow): IPCreate => { return { address: x.address.trim(), label: x.label.trim() }; });
    const macs: MACCreate[] = this.macs.filter((x: MACRow) => x.address.trim().length > 0).map((x: MACRow): MACCreate => { return { address: x.address.trim(), label: x.label.trim() }; });
    const accounts: DeviceAccountCreate[] = this.accounts.filter((x: AccountRow) => x.username.trim().length > 0).map((x: AccountRow): DeviceAccountCreate => { return { username: x.username.trim(), password: x.password, notes: x.notes.trim() }; });
    return {
      name: this.name.trim(),
      device_type: this.type,
      location: this.location.trim(),
      notes: this.notes.trim(),
      is_network_involved: this.network,
      device_level: this.level,
      ips,
      macs,
      accounts,
    };
  }

  private buildUpdate(): DeviceUpdate {
    const ips: IPCreate[] = this.ips.filter((x: IPRow) => x.address.trim().length > 0).map((x: IPRow): IPCreate => { return { address: x.address.trim(), label: x.label.trim() }; });
    const macs: MACCreate[] = this.macs.filter((x: MACRow) => x.address.trim().length > 0).map((x: MACRow): MACCreate => { return { address: x.address.trim(), label: x.label.trim() }; });
    return {
      name: this.name.trim(),
      device_type: this.type,
      location: this.location.trim(),
      notes: this.notes.trim(),
      is_network_involved: this.network,
      device_level: this.level,
      ips,
      macs,
    };
  }

  private async doSave(): Promise<void> {
    if (!this.name.trim()) {
      ToastUtil.error('请输入设备名称');
      return;
    }
    this.saving = true;
    try {
      if (this.isEdit) {
        await updateDevice(this.editId, this.buildUpdate());
        // 更新/新增账号
        for (const a of this.accounts) {
          if (!a.username.trim()) continue;
          if (a.password.trim()) {
            if (a.id > 0) {
              await updateAccountPassword(a.id, a.username.trim(), a.password, a.notes.trim());
            } else {
              await addAccount(this.editId, a.username.trim(), a.password, a.notes.trim());
            }
          }
        }
        // 上传待传文件
        if (this.pendingFiles.length > 0) {
          const names: string[] = this.pendingFiles.map((f: FileRow) => f.name);
          const contents: string[] = this.pendingFiles.map((f: FileRow) => f.path);
          const up = await uploadDeviceFiles(this.editId, names, contents);
          if (up.errors.length > 0) ToastUtil.warning('部分文件上传失败');
        }
        ToastUtil.success('设备已更新');
      } else {
        const d = await createDevice(this.buildPayload());
        for (const a of this.accounts) {
          if (a.username.trim() && a.password.trim()) {
            await addAccount(d.id, a.username.trim(), a.password, a.notes.trim());
          }
        }
        if (this.pendingFiles.length > 0) {
          const names: string[] = this.pendingFiles.map((f: FileRow) => f.name);
          const contents: string[] = this.pendingFiles.map((f: FileRow) => f.path);
          const up = await uploadDeviceFiles(d.id, names, contents);
          if (up.errors.length > 0) ToastUtil.warning('部分文件上传失败');
        }
        ToastUtil.success('设备已创建');
      }
      this.onNavigate(PageKey.Devices);
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '保存失败'));
    } finally {
      this.saving = false;
    }
  }

  private async addType(): Promise<void> {
    if (!this.newType) return;
    try {
      await addConfig('device_types', this.newType);
      this.deviceTypes = Array.from(new Set([...this.deviceTypes, this.newType]));
      this.type = this.newType;
      this.newType = '';
    } catch (e) {
      // 忽略
    }
  }

  @Builder
  headerLeading() {
    DmButton({ text: '← 返回', type: 'text', onTap: () => { this.onCancel(); } })
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({
        icon: this.isEdit ? '✏️' : '➕',
        title: this.isEdit ? '编辑设备' : '添加设备',
        subtitle: this.isEdit ? '修改设备信息、账号密码与附件' : '录入设备信息、IP / MAC、账号密码与附件',
        leading: this.headerLeading
      })

      if (this.loading) {
        CenterLoader()
      } else {
        Scroll() {
          Column({ space: 12 }) {
            // 基本信息
            Column({ space: 10 }) {
              Text('基本信息').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
              TextInput({ text: this.name, placeholder: '如：核心交换机-A01' })
                .width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
                .onChange((v: string) => { this.name = v; })
              Row({ space: 8 }) {
                Select([]).layoutWeight(1)
                Text(this.type).fontSize(13).fontColor(Theme.TEXT).padding(10).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').layoutWeight(1)
                Text(this.level).fontSize(13).fontColor(Theme.TEXT).padding(10).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').layoutWeight(1)
              }
              Row() {
                Text('涉网设备').fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.network }).onChange((v: boolean) => { this.network = v; })
              }
              TextInput({ text: this.location, placeholder: '如：机房A-01机柜' })
                .width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
                .onChange((v: string) => { this.location = v; })
            }
            .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

            // IP 地址
            Column({ space: 8 }) {
              Text('IP 地址').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
              ForEach(this.ips, (ip: IPRow, idx: number) => {
                Row({ space: 8 }) {
                  TextInput({ text: ip.address, placeholder: '192.168.1.1' }).layoutWeight(1).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.ips = this.ips.map((x: IPRow, i: number): IPRow => i === idx ? { id: x.id, address: v, label: x.label } : x); })
                  TextInput({ text: ip.label, placeholder: '如：管理口' }).width(120).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.ips = this.ips.map((x: IPRow, i: number): IPRow => i === idx ? { id: x.id, address: x.address, label: v } : x); })
                  DmButton({ text: '🗑', type: 'text', btnSize: 'sm', onTap: () => { this.removeIp(idx); } })
                }
              })
              DmButton({ text: '添加 IP 地址', type: 'dashed', onTap: () => { this.addIp(); } })
            }
            .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

            // MAC 地址
            Column({ space: 8 }) {
              Text('MAC 地址').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
              ForEach(this.macs, (m: MACRow, idx: number) => {
                Row({ space: 8 }) {
                  TextInput({ text: m.address, placeholder: 'AA:BB:CC:DD:EE:FF' }).layoutWeight(1).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.macs = this.macs.map((x: MACRow, i: number): MACRow => i === idx ? { id: x.id, address: v, label: x.label } : x); })
                  TextInput({ text: m.label, placeholder: '如：主网卡' }).width(120).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.macs = this.macs.map((x: MACRow, i: number): MACRow => i === idx ? { id: x.id, address: x.address, label: v } : x); })
                  DmButton({ text: '🗑', type: 'text', btnSize: 'sm', onTap: () => { this.removeMac(idx); } })
                }
              })
              DmButton({ text: '添加 MAC 地址', type: 'dashed', onTap: () => { this.addMac(); } })
            }
            .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

            // 账号密码
            Column({ space: 8 }) {
              Row() {
                Text('账号密码').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).layoutWeight(1)
                Text('密码将以 Fernet 加密存储').fontSize(11).fontColor(Theme.TEXT_MUTED)
              }
              ForEach(this.accounts, (a: AccountRow, idx: number) => {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    TextInput({ text: a.username, placeholder: 'root' }).width(120).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.accounts = this.accounts.map((x: AccountRow, i: number): AccountRow => i === idx ? { id: x.id, username: v, password: x.password, notes: x.notes } : x); })
                    TextInput({ text: a.password, placeholder: this.isEdit ? '留空则不修改' : '输入密码' }).type(InputType.Password).layoutWeight(1).height(40).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.accounts = this.accounts.map((x: AccountRow, i: number): AccountRow => i === idx ? { id: x.id, username: x.username, password: v, notes: x.notes } : x); })
                    DmButton({ text: '🎲', type: 'text', btnSize: 'sm', onTap: () => { this.genPassword(idx); } })
                    DmButton({ text: '🗑', type: 'text', btnSize: 'sm', onTap: () => { if (a.id > 0) { this.markAccountDelete(a.id); } else { this.removeAccount(idx); } } })
                  }
                  TextInput({ text: a.notes, placeholder: '可选' }).width('100%').height(36).fontSize(13).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.accounts = this.accounts.map((x: AccountRow, i: number): AccountRow => i === idx ? { id: x.id, username: x.username, password: x.password, notes: v } : x); })
                }
              })
              DmButton({ text: '添加账号', type: 'dashed', onTap: () => { this.addAccount(); } })
            }
            .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

            // 附件
            Column({ space: 8 }) {
              Row() {
                Text('附件').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).layoutWeight(1)
                Text('单文件 ≤ 100MB').fontSize(11).fontColor(Theme.TEXT_MUTED)
              }
              if (this.isEdit && this.existingFiles.length > 0) {
                ForEach(this.existingFiles, (f: DeviceFileResponse) => {
                  Row({ space: 10 }) {
                    Text('📎').fontSize(14).width(30).height(30).textAlign(TextAlign.Center).borderRadius(9).linearGradient({ angle: 135, colors: [['#06b6d4', 0], ['#3b82f6', 1]] })
                    Column() {
                      Text(f.original_filename).fontSize(13)
                      Text(`${f.file_type.toUpperCase()} · ${formatSize(f.file_size)}`).fontSize(11).fontColor(Theme.TEXT_MUTED)
                    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                    DmButton({ text: '下载', type: 'text', btnSize: 'sm' })
                    DmButton({ text: '🗑', type: 'text', btnSize: 'sm', onTap: () => { this.markFileDelete(f.id); } })
                  }
                })
              }
              ForEach(this.pendingFiles, (f: FileRow, idx: number) => {
                Row({ space: 10 }) {
                  DmTag({ text: '待上传', color: '#0ea5e9' })
                  Text(f.name).fontSize(13).layoutWeight(1)
                  DmButton({ text: '🗑', type: 'text', btnSize: 'sm', onTap: () => { this.removePending(idx); } })
                }
              })
              DmButton({ text: '选择文件上传', type: 'dashed', onTap: () => { this.pickFile(); } })
            }
            .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

            // 备注
            Column({ space: 8 }) {
              Text('备注').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
              TextArea({ text: this.notes, placeholder: '补充说明，如巡检周期、负责人等' })
                .width('100%').height(80).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
                .onChange((v: string) => { this.notes = v; })
            }
            .width('100%').padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

            // 保存栏
            Row({ space: 10 }) {
              Row() {
                DmButton({ text: '取消', onTap: () => { this.onCancel(); } })
              }
              .layoutWeight(1)
              Row() {
                DmButton({ text: this.isEdit ? '保存修改' : '创建设备', type: 'primary', loading: this.saving, onTap: () => { this.doSave(); } })
              }
              .layoutWeight(1)
            }
            .width('100%')
          }
          .width('100%')
        }
        .layoutWeight(1)
      }

      ConfirmDialog({ visible: this.deleteAccountOpen, title: '删除账号', message: '保存后生效，确定删除此账号？', confirmText: '确认', danger: true, onConfirm: () => { this.doDeleteAccount(); }, onCancel: () => { this.deleteAccountOpen = false; } })
      ConfirmDialog({ visible: this.deleteFileOpen, title: '删除文件', message: '确定删除此文件？', confirmText: '确认', danger: true, onConfirm: () => { this.doDeleteFile(); }, onCancel: () => { this.deleteFileOpen = false; } })
    }
    .width('100%')
  }
}
