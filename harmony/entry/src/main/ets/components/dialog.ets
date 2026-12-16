/**
 * 对话框与提示 — 确认框、输入框、Toast
 */
import { Theme } from './theme';
import { DmButton } from './base';

@Component
export struct ConfirmDialog {
  @Prop visible: boolean = false;
  @Prop title: string = '确认';
  @Prop message: string = '';
  @Prop confirmText: string = '确认';
  @Prop cancelText: string = '取消';
  @Prop danger: boolean = false;
  onConfirm: () => void = () => {};
  onCancel: () => void = () => {};

  build() {
    if (this.visible) {
      Stack() {
        Column() {
        }
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.4)')
        .onClick(() => this.onCancel())
        Column({ space: 16 }) {
          Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%').textAlign(TextAlign.Center)
          if (this.message) {
            Text(this.message).fontSize(14).fontColor(Theme.TEXT_SUB).lineHeight(1.6).width('100%').textAlign(TextAlign.Center)
          }
          Row({ space: 12 }) {
            DmButton({ text: this.cancelText, type: 'text', onTap: () => this.onCancel() })
            DmButton({ text: this.confirmText, type: this.danger ? 'danger' : 'primary', onTap: () => this.onConfirm() })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('80%')
        .padding(22)
        .backgroundColor(Theme.BG_CARD)
        .borderRadius(Theme.RADIUS_LG)
        .shadow(Theme.SHADOW_LG)
      }
      .width('100%')
      .height('100%')
      .position({ x: 0, y: 0 })
    }
  }
}

@Component
export struct InputDialog {
  @Prop visible: boolean = false;
  @Prop title: string = '输入';
  @Prop placeholder: string = '';
  @Prop value: string = '';
  @Prop confirmText: string = '确定';
  @Prop cancelText: string = '取消';
  onConfirm: (v: string) => void = () => {};
  onCancel: () => void = () => {};
  @State inputValue: string = '';

  aboutToAppear(): void {
    this.inputValue = this.value;
  }

  build() {
    if (this.visible) {
      Stack() {
        Column() {
        }
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.4)')
        .onClick(() => this.onCancel())
        Column({ space: 16 }) {
          Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%').textAlign(TextAlign.Center)
          TextInput({ text: this.inputValue, placeholder: this.placeholder })
            .width('100%')
            .height(44)
            .fontSize(14)
            .borderRadius(Theme.RADIUS_SM)
            .backgroundColor('#f8fafc')
            .onChange((v: string) => { this.inputValue = v; })
          Row({ space: 12 }) {
            DmButton({ text: this.cancelText, type: 'text', onTap: () => this.onCancel() })
            DmButton({ text: this.confirmText, type: 'primary', onTap: () => this.onConfirm(this.inputValue) })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('82%')
        .padding(22)
        .backgroundColor(Theme.BG_CARD)
        .borderRadius(Theme.RADIUS_LG)
        .shadow(Theme.SHADOW_LG)
      }
      .width('100%')
      .height('100%')
      .position({ x: 0, y: 0 })
    }
  }
}

/** Toast 提示状态 */
export class ToastState {
  message: string = '';
  type: string = 'info'; // info | success | error | warning
  visible: boolean = false;
}

@Component
export struct ToastView {
  @Link toast: ToastState;
  private timer: number = -1;

  aboutToAppear(): void {
    // 由父组件控制
  }

  build() {
    if (this.toast.visible) {
      Text(this.toast.message)
        .fontSize(13.5)
        .fontColor('#ffffff')
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .borderRadius(Theme.RADIUS_MD)
        .backgroundColor(this.toast.type === 'error' ? Theme.ERROR : this.toast.type === 'success' ? Theme.SUCCESS : this.toast.type === 'warning' ? Theme.WARNING : Theme.TEXT)
        .position({ x: '50%', y: '50%' })
        .translate({ x: '-50%', y: '-50%' })
    }
  }
}

/** 全局 Toast 工具 */
export class ToastUtil {
  private static state: ToastState = new ToastState();
  private static timer: number = -1;

  static getState(): ToastState {
    return ToastUtil.state;
  }

  static show(message: string, type: string = 'info'): void {
    ToastUtil.state.message = message;
    ToastUtil.state.type = type;
    ToastUtil.state.visible = true;
    if (ToastUtil.timer >= 0) {
      clearTimeout(ToastUtil.timer);
    }
    ToastUtil.timer = setTimeout(() => {
      ToastUtil.state.visible = false;
    }, 2500);
  }

  static success(msg: string): void { ToastUtil.show(msg, 'success'); }
  static error(msg: string): void { ToastUtil.show(msg, 'error'); }
  static info(msg: string): void { ToastUtil.show(msg, 'info'); }
  static warning(msg: string): void { ToastUtil.show(msg, 'warning'); }
}
