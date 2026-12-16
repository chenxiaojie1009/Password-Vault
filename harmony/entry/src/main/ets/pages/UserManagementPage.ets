/**
 * 用户管理 — 与前端 UserManagement.tsx 对齐
 * 用户列表、添加/编辑/重置密码/启用禁用/删除、导入导出
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, PageHeader, CenterLoader } from '../components/base';
import { ConfirmDialog, InputDialog } from '../components/dialog';
import { ToastUtil } from '../components/dialog';
import { listUsers, createUser, updateUser, resetUserPassword, deleteUser, exportAll, importUsers, getConfig } from '../net/api';
import type { ConfigItem } from '../net/api';
import { getErrorMessage, generatePassword } from '../common/utils';
import { saveToSandbox } from '../common/fileutil';
import { ROLE_COLORS } from '../common/constants';
import type { UserResponse } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

interface RoleOption { key: string; label: string; }

@Component
export struct UserManagementPage {
  @State data: UserResponse[] = [];
  @State loading: boolean = false;
  @State createOpen: boolean = false;
  @State editOpen: boolean = false;
  @State resetOpen: boolean = false;
  @State toggleOpen: boolean = false;
  @State deleteOpen: boolean = false;
  @State importOpen: boolean = false;
  @State editUser: UserResponse | null = null;
  @State resetUser: UserResponse | null = null;
  @State toggleUser: UserResponse | null = null;
  @State deleteUser: UserResponse | null = null;
  @State roleOptions: Record<string, string> = { 'admin': '管理员', 'editor': '编辑者', 'viewer': '查看者', 'operator': '运维者' };
  // 表单
  @State cUsername: string = '';
  @State cPassword: string = '';
  @State cDisplay: string = '';
  @State cRole: string = 'viewer';
  @State eDisplay: string = '';
  @State eRole: string = '';
  @State ePassword: string = '';
  @State eConfirm: string = '';
  @State eMustChange: boolean = false;
  @State rPassword: string = '';
  @State rConfirm: string = '';
  @State importName: string = '';
  @State importPath: string = '';
  onNavigate: (p: PageKey) => void = () => {};

  aboutToAppear(): void {
    this.fetchUsers();
    this.loadRoles();
  }

  private async fetchUsers(): Promise<void> {
    this.loading = true;
    try {
      this.data = await listUsers();
    } catch (e) {
      // 保留
    } finally {
      this.loading = false;
    }
  }

  private async loadRoles(): Promise<void> {
    try {
      const r = await getConfig('user_roles');
      const map: Record<string, string> = { 'admin': '管理员', 'editor': '编辑者', 'viewer': '查看者', 'operator': '运维者' };
      r.forEach((i: ConfigItem) => { if (!map[i.value]) map[i.value] = i.value; });
      this.roleOptions = map;
    } catch (e) {
      // 忽略
    }
  }

  private roleList(): RoleOption[] {
    return Object.keys(this.roleOptions).map((k: string): RoleOption => { return { key: k, label: this.roleOptions[k] }; });
  }

  private openEdit(u: UserResponse): void {
    this.editUser = u;
    this.eDisplay = u.display_name;
    this.eRole = u.role;
    this.ePassword = '';
    this.eConfirm = '';
    this.eMustChange = u.must_change_password;
    this.editOpen = true;
  }

  private openReset(u: UserResponse): void {
    this.resetUser = u;
    this.rPassword = '';
    this.rConfirm = '';
    this.resetOpen = true;
  }

  private async doCreate(): Promise<void> {
    if (!this.cUsername || this.cUsername.length < 2) { ToastUtil.error('用户名至少2位'); return; }
    if (this.cPassword.length < 6) { ToastUtil.error('密码至少6位'); return; }
    try {
      await createUser(this.cUsername, this.cPassword, this.cDisplay, this.cRole);
      ToastUtil.success('创建成功');
      this.createOpen = false;
      this.cUsername = ''; this.cPassword = ''; this.cDisplay = ''; this.cRole = 'viewer';
      this.fetchUsers();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '创建失败'));
    }
  }

  private async doEdit(): Promise<void> {
    if (!this.editUser) return;
    if (this.ePassword && this.ePassword.length < 6) { ToastUtil.error('密码至少6位'); return; }
    if (this.ePassword && this.ePassword !== this.eConfirm) { ToastUtil.error('两次密码不一致'); return; }
    const payload: Record<string, string | boolean> = {};
    if (this.eDisplay !== this.editUser.display_name) payload.display_name = this.eDisplay;
    if (this.eRole !== this.editUser.role) payload.role = this.eRole;
    if (this.ePassword) payload.password = this.ePassword;
    if (this.eMustChange !== this.editUser.must_change_password) payload.must_change_password = this.eMustChange;
    try {
      await updateUser(this.editUser.id, payload);
      ToastUtil.success('更新成功');
      this.editOpen = false;
      this.editUser = null;
      this.fetchUsers();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '更新失败'));
    }
  }

  private async doReset(): Promise<void> {
    if (!this.resetUser) return;
    if (this.rPassword.length < 6) { ToastUtil.error('密码至少6位'); return; }
    if (this.rPassword !== this.rConfirm) { ToastUtil.error('两次密码不一致'); return; }
    try {
      await resetUserPassword(this.resetUser.id, this.rPassword);
      ToastUtil.success('密码已重置，用户下次登录需修改密码');
      this.resetOpen = false;
      this.resetUser = null;
      this.rPassword = ''; this.rConfirm = '';
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '重置失败'));
    }
  }

  private async doToggle(): Promise<void> {
    if (!this.toggleUser) return;
    try {
      const togglePayload: Record<string, string | boolean> = { 'is_active': !this.toggleUser.is_active };
      await updateUser(this.toggleUser.id, togglePayload);
      ToastUtil.success(this.toggleUser.is_active ? '已禁用' : '已启用');
      this.toggleOpen = false;
      this.fetchUsers();
    } catch (e) {
      ToastUtil.error('操作失败');
    }
  }

  private async doDelete(): Promise<void> {
    if (!this.deleteUser) return;
    try {
      await deleteUser(this.deleteUser.id);
      ToastUtil.success('已删除');
      this.deleteOpen = false;
      this.fetchUsers();
    } catch (e) {
      ToastUtil.error('删除失败');
    }
  }

  private async doExportAll(): Promise<void> {
    try {
      const res = await exportAll();
      const path = saveToSandbox(res.data, res.filename);
      ToastUtil.success(`已导出到 ${path}`);
    } catch (e) {
      ToastUtil.error('导出失败');
    }
  }

  private async doImport(): Promise<void> {
    if (!this.importName) { ToastUtil.error('请选择文件'); return; }
    try {
      const res = await importUsers(this.importName, this.importPath);
      ToastUtil.success(`导入完成：共 ${res.total} 条，成功 ${res.success}`);
      this.importOpen = false;
      this.fetchUsers();
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '导入失败'));
    }
  }

  private genPassword(): void {
    this.rPassword = generatePassword();
    this.rConfirm = this.rPassword;
  }

  @Builder
  headerExtra() {
    Row({ space: 8 }) {
      DmButton({ text: '导出全部', btnSize: 'sm', onTap: () => { this.doExportAll(); } })
      DmButton({ text: '导入用户', btnSize: 'sm', onTap: () => { this.importOpen = true; } })
      DmButton({ text: '添加用户', type: 'primary', btnSize: 'sm', onTap: () => { this.createOpen = true; } })
    }
  }

  build() {
    Column({ space: 12 }) {
      PageHeader({ icon: '👥', title: '用户管理', subtitle: `共 ${this.data.length} 个账号 · 按角色分级授权`, extra: this.headerExtra })

      if (this.loading) {
        CenterLoader()
      } else if (this.data.length === 0) {
        EmptyState({ icon: '👥', title: '暂无用户', desc: '添加用户后可按角色分配设备查看与编辑权限', actionText: '添加用户', onAction: () => { this.createOpen = true; } })
      } else {
        Row() {
          Text('用户').fontSize(11).fontColor(Theme.TEXT_MUTED).width(200)
          Text('角色').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
          Text('状态').fontSize(11).fontColor(Theme.TEXT_MUTED).width(100)
          Text('下次改密').fontSize(11).fontColor(Theme.TEXT_MUTED).width(80)
          Text('操作').fontSize(11).fontColor(Theme.TEXT_MUTED).width(200)
        }
        .width('100%').padding({ top: 8, bottom: 8, left: 12, right: 12 }).backgroundColor('#f8fafc').borderRadius(Theme.RADIUS_SM)
        ForEach(this.data, (u: UserResponse) => {
          Row() {
            Row({ space: 10 }) {
              Text((u.display_name || u.username || '?').slice(0, 1).toUpperCase()).fontSize(13).fontColor('#fff').width(32).height(32).textAlign(TextAlign.Center).borderRadius(16).backgroundColor(Theme.PRIMARY)
              Column() {
                Text(u.display_name || u.username).fontSize(13).fontWeight(FontWeight.Medium)
                Text('@' + u.username).fontSize(11).fontColor(Theme.TEXT_MUTED)
              }.alignItems(HorizontalAlign.Start)
            }.width(200)
            Row() {
              DmTag({ text: this.roleOptions[u.role] || u.role, color: ROLE_COLORS[u.role] || '#94a3b8' })
            }
            .width(100)
            Row({ space: 6 }) {
              Column().width(8).height(8).borderRadius(4).backgroundColor(u.is_active ? '#10b981' : '#cbd5e1')
              Text(u.is_active ? '正常' : '已禁用').fontSize(12).fontColor(u.is_active ? '#059669' : Theme.TEXT_MUTED)
            }.width(100)
            Text(u.must_change_password ? '需要' : '-').fontSize(12).fontColor(u.must_change_password ? '#f59e0b' : Theme.TEXT_MUTED).width(80)
            Row({ space: 4 }) {
              DmButton({ text: '编辑', type: 'text', btnSize: 'sm', onTap: () => { this.openEdit(u); } })
              DmButton({ text: '重置', type: 'text', btnSize: 'sm', onTap: () => { this.openReset(u); } })
              DmButton({ text: u.is_active ? '禁用' : '启用', type: 'text', btnSize: 'sm', onTap: () => { this.toggleUser = u; this.toggleOpen = true; } })
              DmButton({ text: '删除', type: 'text', btnSize: 'sm', onTap: () => { this.deleteUser = u; this.deleteOpen = true; } })
            }.width(200)
          }
          .width('100%').padding(12).border({ width: { bottom: 1 }, color: Theme.LINE })
        })
      }

      // 添加用户弹窗
      if (this.createOpen) { this.CreateModal() }
      if (this.editOpen) { this.EditModal() }
      if (this.resetOpen) { this.ResetModal() }
      ConfirmDialog({ visible: this.toggleOpen, title: this.toggleUser?.is_active ? '禁用用户' : '启用用户', message: this.toggleUser?.is_active ? '确定禁用该用户？' : '确定启用该用户？', confirmText: '确认', onConfirm: () => { this.doToggle(); }, onCancel: () => { this.toggleOpen = false; } })
      ConfirmDialog({ visible: this.deleteOpen, title: '删除用户', message: '确定删除该用户？删除后不可恢复', confirmText: '确认', danger: true, onConfirm: () => { this.doDelete(); }, onCancel: () => { this.deleteOpen = false; } })
      InputDialog({ visible: this.importOpen, title: '批量导入用户', placeholder: '输入文件名', value: this.importName, confirmText: '导入', onConfirm: (v: string) => { this.importName = v; this.doImport(); }, onCancel: () => { this.importOpen = false; } })
    }
    .width('100%')
  }

  @Builder
  CreateModal() {
    this.UserModal('添加用户', '创建', () => { this.doCreate(); }, () => { this.createOpen=false; }, this.cUsername, this.cPassword, this.cDisplay, this.cRole, false, (f: string, v: string) => {
      if (f === 'username') this.cUsername = v;
      else if (f === 'password') this.cPassword = v;
      else if (f === 'display') this.cDisplay = v;
      else if (f === 'role') this.cRole = v;
    })
  }

  @Builder
  EditModal() {
    this.UserModal('编辑用户 — ' + (this.editUser?.username || ''), '保存', () => { this.doEdit(); }, () => { this.editOpen=false; this.editUser=null; }, this.eDisplay, this.ePassword, '', this.eRole, this.eMustChange, (f: string, v: string) => {
      if (f === 'display') this.eDisplay = v;
      else if (f === 'password') this.ePassword = v;
      else if (f === 'role') this.eRole = v;
    })
  }

  @Builder
  UserModal(title: string, okText: string, onOk: () => void, onCancel: () => void, display: string, password: string, username: string, role: string, mustChange: boolean, setter: (f: string, v: string) => void) {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)').onClick(onCancel)
      Column({ space: 12 }) {
        Text(title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        if (this.createOpen) {
          TextInput({ text: this.cUsername, placeholder: '用户名' }).width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { setter('username', v); })
        }
        TextInput({ text: this.cPassword || this.ePassword, placeholder: '密码（至少6位）' }).type(InputType.Password).width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { setter('password', v); })
        if (this.editOpen) {
          TextInput({ text: this.eConfirm, placeholder: '确认新密码' }).type(InputType.Password).width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.eConfirm = v; })
        }
        TextInput({ text: display, placeholder: '显示名称' }).width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { setter('display', v); })
        // 角色选择
        Text('角色').fontSize(13).fontColor(Theme.TEXT_SUB).width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.roleList(), (r: RoleOption) => {
            Row() {
              DmTag({ text: r.label, color: role === r.key ? (ROLE_COLORS[r.key] || Theme.PRIMARY) : '#94a3b8' })
            }
            .onClick(() => { setter('role', r.key); })
          })
        }
        if (this.editOpen) {
          Row() {
            Text('强制下次登录修改密码').fontSize(13).fontColor(Theme.TEXT).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.eMustChange }).onChange((v: boolean) => { this.eMustChange = v; })
          }
        }
        Row({ space: 10 }) {
          DmButton({ text: '取消', type: 'text', onTap: onCancel })
          DmButton({ text: okText, type: 'primary', onTap: onOk })
        }.width('100%').justifyContent(FlexAlign.Center)
      }
      .width('80%').padding(22).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }

  @Builder
  ResetModal() {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)').onClick(() => { this.resetOpen = false; })
      Column({ space: 12 }) {
        Text('重置密码 — ' + (this.resetUser?.username || '')).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        TextInput({ text: this.rPassword, placeholder: '新密码（至少6位）' }).type(InputType.Password).width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.rPassword = v; })
        TextInput({ text: this.rConfirm, placeholder: '确认新密码' }).type(InputType.Password).width('100%').height(42).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.rConfirm = v; })
        DmButton({ text: '生成强密码', type: 'text', btnSize: 'sm', onTap: () => { this.genPassword(); } })
        Row({ space: 10 }) {
          DmButton({ text: '取消', type: 'text', onTap: () => { this.resetOpen = false; } })
          DmButton({ text: '重置', type: 'primary', onTap: () => { this.doReset(); } })
        }.width('100%').justifyContent(FlexAlign.Center)
      }
      .width('80%').padding(22).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }
}
