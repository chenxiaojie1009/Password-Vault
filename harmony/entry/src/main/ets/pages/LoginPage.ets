/**
 * 登录页 — 与前端 Login.tsx 对齐
 * 登录 + 首次改密、品牌区、功能特性、记住用户名
 * 美化版：深色品牌区 + 玻璃拟态登录卡片 + 渐变主按钮
 */
import { Theme } from '../components/theme';
import { DmButton, GradientButton } from '../components/base';
import { PasswordStrengthMeter } from '../components/charts';
import { ConfirmDialog, ToastUtil } from '../components/dialog';
import { login, setServer, getServerOrigin, changeMyPassword } from '../net/api';
import { generatePassword, getErrorMessage } from '../common/utils';
import { DEFAULT_SERVER_URL } from '../common/constants';
import type { TokenResponse } from '../common/types';
import { router } from '@kit.ArkUI';

interface Feature {
  icon: string;
  title: string;
  desc: string;
  grad: string;
}

@Entry
@Component
struct LoginPage {
  @State username: string = '';
  @State password: string = '';
  @State remember: boolean = true;
  @State loading: boolean = false;
  @State changePwdOpen: boolean = false;
  @State loginDisplay: string = '';
  @State oldPwd: string = '';
  @State newPwd: string = '';
  @State confirmPwd: string = '';
  @State changing: boolean = false;
  @State serverInput: string = '';
  @State serverDialogOpen: boolean = false;
  private features: Feature[] = [
    { icon: '🔑', title: '密码加密存储', desc: 'Fernet 对称加密，解密查看受权限约束', grad: '#3b82f6,#6366f1' },
    { icon: '👥', title: '四级权限管控', desc: '设备分级 + 涉网设备隔离查看', grad: '#10b981,#059669' },
    { icon: '📋', title: '全量审计留痕', desc: '登录、增删改、导出操作全程可追溯', grad: '#f59e0b,#ea580c' },
    { icon: '💾', title: '一键备份还原', desc: '每日凌晨自动备份，随时回滚历史版本', grad: '#8b5cf6,#ec4899' },
  ];

  aboutToAppear(): void {
    this.loadServer();
  }

  private async loadServer(): Promise<void> {
    const origin = getServerOrigin();
    this.serverInput = origin || DEFAULT_SERVER_URL;
  }

  private async doLogin(): Promise<void> {
    if (this.username.length === 0 || this.password.length === 0) {
      ToastUtil.error('请输入用户名和密码');
      return;
    }
    this.loading = true;
    try {
      const res: TokenResponse = await login(this.username, this.password);
      if (res.must_change_password) {
        this.loginDisplay = res.display_name || res.username;
        this.changePwdOpen = true;
      } else {
        ToastUtil.success('欢迎回来，' + (res.display_name || res.username));
        this.goHome();
      }
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '登录失败'));
    } finally {
      this.loading = false;
    }
  }

  private async doChangePassword(): Promise<void> {
    if (this.newPwd.length < 6) { ToastUtil.error('新密码至少6位'); return; }
    if (this.newPwd !== this.confirmPwd) { ToastUtil.error('两次密码不一致'); return; }
    if (this.newPwd === this.oldPwd) { ToastUtil.error('新密码不能与旧密码相同'); return; }
    this.changing = true;
    try {
      await changeMyPassword(this.oldPwd, this.newPwd);
      ToastUtil.success('密码修改成功，请重新登录');
      this.changePwdOpen = false;
      this.oldPwd = '';
      this.newPwd = '';
      this.confirmPwd = '';
      this.password = '';
    } catch (e) {
      ToastUtil.error(getErrorMessage(e, '修改失败'));
    } finally {
      this.changing = false;
    }
  }

  private goHome(): void {
    router.replaceUrl({ url: 'pages/Index' });
  }

  private async doSaveServer(): Promise<void> {
    if (this.serverInput.length === 0) { ToastUtil.error('请输入服务器地址'); return; }
    await setServer(this.serverInput);
    this.serverDialogOpen = false;
    ToastUtil.success('服务器已保存');
  }

  private genPassword(): void {
    this.newPwd = generatePassword();
    this.confirmPwd = this.newPwd;
  }

  build() {
    Stack() {
      Row() {
        // 品牌区（深色渐变）
        Column() {
          Column({ space: 8 }) {
            Row({ space: 12 }) {
              Text('🛡️')
                .fontSize(26)
                .width(56).height(56)
                .textAlign(TextAlign.Center)
                .borderRadius(18)
                .linearGradient({ angle: 135, colors: [['#3b82f6', 0], ['#8b5cf6', 1]] })
                .shadow({ radius: 16, color: 'rgba(99,102,241,0.55)', offsetX: 0, offsetY: 8 })
              Column() {
                Text('设备管理器').fontSize(22).fontWeight(FontWeight.Bold).fontColor('#ffffff')
                Text('DEVICE MANAGER').fontSize(11).fontColor('rgba(255,255,255,0.5)').letterSpacing(2)
              }
            }
            Text('内网服务器、交换机、路由器等设备的\n账号密码集中管理平台')
              .fontSize(16)
              .fontColor('rgba(255,255,255,0.86)')
              .lineHeight(1.7)
              .margin({ top: 28 })
          }
          .alignItems(HorizontalAlign.Start)

          Column({ space: 12 }) {
            ForEach(this.features, (f: Feature) => {
              Row({ space: 12 }) {
                Text(f.icon)
                  .fontSize(17)
                  .width(38).height(38)
                  .textAlign(TextAlign.Center)
                  .borderRadius(12)
                  .linearGradient({ angle: 135, colors: [[f.grad.split(',')[0], 0], [f.grad.split(',')[1], 1]] })
                Column() {
                  Text(f.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#ffffff')
                  Text(f.desc).fontSize(12.5).fontColor('rgba(255,255,255,0.48)').margin({ top: 2 })
                }
              }
              .width('100%')
              .padding('12px 16px')
              .borderRadius(16)
              .backgroundColor('rgba(255,255,255,0.055)')
              .border({ width: 1, color: 'rgba(255,255,255,0.08)' })
            })
          }
          .margin({ top: 30 })
        }
        .layoutWeight(1)
        .height('100%')
        .padding('0 48px')
        .justifyContent(FlexAlign.Center)
        .linearGradient({ angle: 135, colors: [['#0b1225', 0], ['#171a3f', 0.45], ['#2a1f5c', 1]] })

        // 登录卡片
        Column() {
          Column({ space: 10 }) {
            Text('🛡️')
              .fontSize(30)
              .width(64).height(64)
              .textAlign(TextAlign.Center)
              .borderRadius(20)
              .linearGradient({ angle: 135, colors: [['#3b82f6', 0], ['#8b5cf6', 1]] })
              .shadow({ radius: 16, color: 'rgba(59,130,246,0.5)', offsetX: 0, offsetY: 8 })
            Text('欢迎回来').fontSize(22).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
            Text('登录后继续管理内网设备凭据').fontSize(13).fontColor(Theme.TEXT_MUTED)
          }
          .margin({ bottom: 26 })

          Column({ space: 14 }) {
            Column({ space: 6 }) {
              Text('用户名').fontSize(12.5).fontColor(Theme.TEXT_SUB).width('100%')
              TextInput({ text: this.username, placeholder: '输入用户名' })
                .width('100%').height(48).fontSize(14).borderRadius(Theme.RADIUS_MD).backgroundColor('#f8fafc')
                .border({ width: 1, color: Theme.LINE })
                .onChange((v: string) => { this.username = v; })
            }
            Column({ space: 6 }) {
              Text('密码').fontSize(12.5).fontColor(Theme.TEXT_SUB).width('100%')
              TextInput({ text: this.password, placeholder: '输入密码' })
                .type(InputType.Password)
                .width('100%').height(48).fontSize(14).borderRadius(Theme.RADIUS_MD).backgroundColor('#f8fafc')
                .border({ width: 1, color: Theme.LINE })
                .onChange((v: string) => { this.password = v; })
            }
            Row() {
              Checkbox({ name: 'remember' }).select(this.remember).onChange((v: boolean) => { this.remember = v; })
              Text('记住用户名').fontSize(13).fontColor(Theme.TEXT_SUB)
            }
            .width('100%')
            Row() {
              GradientButton({ text: this.loading ? '' : '登 录', btnSize: 'lg', loading: this.loading, onTap: () => { this.doLogin(); } })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            Text('首次登录需修改默认密码 · 所有操作均记录审计日志')
              .fontSize(12).fontColor(Theme.TEXT_MUTED).textAlign(TextAlign.Center).lineHeight(1.9).margin({ top: 8 })
          }
          .width('100%')

          Row() {
            DmButton({ text: '🔗 服务器设置', type: 'text', btnSize: 'sm', onTap: () => { this.serverDialogOpen = true; } })
          }
          .margin({ top: 16 })
        }
        .width(440)
        .padding('0 48px')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Theme.BG_PAGE)
      }
      .width('100%')
      .height('100%')

      if (this.changePwdOpen) { this.ChangePwdModal() }
      if (this.serverDialogOpen) { this.ServerModal() }
    }
    .width('100%').height('100%')
  }

  @Builder
  ChangePwdModal() {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)')
      Column({ space: 12 }) {
        Text('首次登录 — 修改密码').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        Text(`欢迎 ${this.loginDisplay}，首次登录请修改默认密码：`).fontSize(13).fontColor(Theme.TEXT_SUB)
        Column({ space: 6 }) {
          Text('当前密码').fontSize(12.5).fontColor(Theme.TEXT_SUB).width('100%')
          TextInput({ text: this.oldPwd, placeholder: '当前密码' }).type(InputType.Password).width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.oldPwd = v; })
        }
        Column({ space: 6 }) {
          Text('新密码').fontSize(12.5).fontColor(Theme.TEXT_SUB).width('100%')
          TextInput({ text: this.newPwd, placeholder: '新密码（至少6位）' }).type(InputType.Password).width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.newPwd = v; })
        }
        PasswordStrengthMeter({ password: this.newPwd })
        Column({ space: 6 }) {
          Text('确认新密码').fontSize(12.5).fontColor(Theme.TEXT_SUB).width('100%')
          TextInput({ text: this.confirmPwd, placeholder: '确认新密码' }).type(InputType.Password).width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc').onChange((v: string) => { this.confirmPwd = v; })
        }
        DmButton({ text: '生成强密码', type: 'text', btnSize: 'sm', onTap: () => { this.genPassword(); } })
        Row() {
          GradientButton({ text: '确认修改', loading: this.changing, onTap: () => { this.doChangePassword(); } })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
      .width('82%').padding(22).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_XL).shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }

  @Builder
  ServerModal() {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)').onClick(() => { this.serverDialogOpen = false; })
      Column({ space: 12 }) {
        Text('确认服务器地址').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        Text('请输入 HTTPS 服务器地址，例如 https://192.168.1.5:8000').fontSize(12).fontColor(Theme.TEXT_MUTED)
        TextInput({ text: this.serverInput, placeholder: 'https://192.168.1.5:8000' })
          .width('100%').height(44).fontSize(14).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
          .border({ width: 1, color: Theme.LINE })
          .onChange((v: string) => { this.serverInput = v; })
        Text('自签名证书首次连接按指纹确认后记住（TOFU）。').fontSize(11.5).fontColor(Theme.TEXT_MUTED)
        Row({ space: 10 }) {
          Row() {
            DmButton({ text: '取消', type: 'text', onTap: () => { this.serverDialogOpen = false; } })
          }
          .layoutWeight(1)
          Row() {
            GradientButton({ text: '保存并连接', onTap: () => { this.doSaveServer(); } })
          }
          .layoutWeight(1)
        }
        .width('100%')
      }
      .width('82%').padding(22).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_XL).shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }
}
