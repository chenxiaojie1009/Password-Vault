/**
 * 基础 UI 组件 — 标签、按钮、卡片、空状态、加载、分页、分段选择器
 * 美化版：渐变主色按钮、层次阴影卡片、精致标签
 */
import { Theme } from './theme';

@Component
export struct DmTag {
  @Prop text: string = '';
  @Prop color: string = Theme.TEXT_MUTED;
  @Prop fontSize: number = 12;

  build() {
    Text(this.text)
      .fontSize(this.fontSize)
      .fontColor(this.color)
      .fontWeight(FontWeight.Medium)
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .borderRadius(Theme.RADIUS_SM)
      .backgroundColor(this.color + '14')
  }
}

@Component
export struct DmButton {
  @Prop text: string = '';
  @Prop type: string = 'default';
  @Prop btnSize: string = 'md';
  @Prop disabled: boolean = false;
  @Prop loading: boolean = false;
  @Prop icon: string = '';
  onTap: () => void = () => {};

  private isPrimary(): boolean { return this.type === 'primary'; }
  private isDanger(): boolean { return this.type === 'danger'; }
  private isSuccess(): boolean { return this.type === 'success'; }
  private isText(): boolean { return this.type === 'text'; }

  private bgColor(): string {
    if (this.isPrimary()) return Theme.PRIMARY;
    if (this.isDanger()) return Theme.ERROR;
    if (this.isSuccess()) return Theme.SUCCESS;
    if (this.isText()) return 'transparent';
    return '#f1f5f9';
  }

  private textColor(): string {
    if (this.isPrimary() || this.isDanger() || this.isSuccess()) return '#ffffff';
    if (this.isText()) return Theme.PRIMARY;
    return Theme.TEXT;
  }

  private padV(): number {
    if (this.btnSize === 'lg') return 12;
    return this.btnSize === 'sm' ? 6 : 8;
  }

  private padH(): number {
    if (this.btnSize === 'lg') return 22;
    return this.btnSize === 'sm' ? 12 : 16;
  }

  private fs(): number {
    if (this.btnSize === 'lg') return 15;
    return this.btnSize === 'sm' ? 12 : 14;
  }

  build() {
    Button({ type: this.isText() ? ButtonType.Normal : ButtonType.Capsule }) {
      Row({ space: 6 }) {
        if (this.icon.length > 0) {
          Text(this.icon).fontSize(this.fs())
        }
        if (this.loading) {
          LoadingProgress().width(this.fs() + 2).height(this.fs() + 2).color(this.textColor())
        } else {
          Text(this.text).fontSize(this.fs()).fontColor(this.textColor()).fontWeight(FontWeight.Medium)
        }
      }
    }
    .backgroundColor(this.bgColor())
    .borderRadius(this.isText() ? Theme.RADIUS_SM : Theme.RADIUS_MD)
    .padding({ left: this.padH(), right: this.padH(), top: this.padV(), bottom: this.padV() })
    .enabled(!this.disabled && !this.loading)
    .opacity(this.disabled ? 0.5 : 1)
    .onClick(() => this.onTap())
  }
}

/**
 * 渐变主按钮 — 用于主要 CTA
 */
@Component
export struct GradientButton {
  @Prop text: string = '';
  @Prop btnSize: string = 'md';
  @Prop loading: boolean = false;
  @Prop icon: string = '';
  onTap: () => void = () => {};

  private padV(): number { return this.btnSize === 'lg' ? 12 : 8; }
  private padH(): number { return this.btnSize === 'lg' ? 22 : 16; }
  private fs(): number { return this.btnSize === 'lg' ? 15 : 14; }

  build() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 6 }) {
        if (this.icon.length > 0) {
          Text(this.icon).fontSize(this.fs())
        }
        if (this.loading) {
          LoadingProgress().width(this.fs() + 2).height(this.fs() + 2).color('#ffffff')
        } else {
          Text(this.text).fontSize(this.fs()).fontColor('#ffffff').fontWeight(FontWeight.Medium)
        }
      }
    }
    .linearGradient({ angle: 135, colors: [['#3b82f6', 0], ['#8b5cf6', 1]] })
    .borderRadius(Theme.RADIUS_MD)
    .padding({ left: this.padH(), right: this.padH(), top: this.padV(), bottom: this.padV() })
    .shadow({ radius: 12, color: 'rgba(59,130,246,0.28)', offsetX: 0, offsetY: 6 })
    .enabled(!this.loading)
    .onClick(() => this.onTap())
  }
}

@Component
export struct DmCard {
  @Prop title: string = '';
  @Prop pad: number = 16;
  @BuilderParam body: () => void;

  build() {
    Column() {
      if (this.title.length > 0) {
        Text(this.title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: 12 })
      }
      this.body()
    }
    .width('100%')
    .padding(this.pad)
    .backgroundColor(Theme.BG_CARD)
    .borderRadius(Theme.RADIUS_LG)
    .shadow(Theme.SHADOW)
    .border({ width: 1, color: Theme.LINE })
  }
}

@Component
export struct EmptyState {
  @Prop icon: string = '📭';
  @Prop title: string = '暂无数据';
  @Prop desc: string = '';
  @Prop actionText: string = '';
  onAction: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Text(this.icon).fontSize(48)
      Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT)
      if (this.desc.length > 0) {
        Text(this.desc).fontSize(12.5).fontColor(Theme.TEXT_MUTED).textAlign(TextAlign.Center).maxLines(2)
      }
      if (this.actionText.length > 0) {
        DmButton({ text: this.actionText, type: 'primary', btnSize: 'sm', onTap: this.onAction })
      }
    }
    .width('100%')
    .padding({ top: 40, bottom: 40 })
    .justifyContent(FlexAlign.Center)
  }
}

@Component
export struct Spinner {
  build() {
    LoadingProgress().width(28).height(28).color(Theme.PRIMARY)
  }
}

@Component
export struct PageHeader {
  @Prop icon: string = '🛡️';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Builder
  emptyBuilder() {}
  @BuilderParam leading: () => void = this.emptyBuilder;
  @BuilderParam extra: () => void = this.emptyBuilder;

  build() {
    Row() {
      this.leading()
      Row({ space: 8 }) {
        Text(this.icon).fontSize(20)
        Text(this.title).fontSize(20).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
      }
      .layoutWeight(1)
      this.extra()
    }
    .width('100%')
    .padding({ top: 4, bottom: 16 })
    .alignItems(VerticalAlign.Center)
  }
}

@Component
export struct Segmented {
  @Prop options: string[] = [];
  @Prop selected: string = '';
  onSelected: (v: string) => void = () => {};

  build() {
    Row() {
      ForEach(this.options, (opt: string) => {
        Text(opt)
          .fontSize(13)
          .fontColor(this.selected === opt ? Theme.TEXT : Theme.TEXT_MUTED)
          .fontWeight(this.selected === opt ? FontWeight.Medium : FontWeight.Normal)
          .padding({ left: 14, right: 14, top: 6, bottom: 6 })
          .backgroundColor(this.selected === opt ? '#ffffff' : 'transparent')
          .borderRadius(Theme.RADIUS_SM)
          .margin(2)
          .onClick(() => this.onSelected(opt))
      })
    }
    .backgroundColor('#f1f5f9')
    .borderRadius(Theme.RADIUS_MD)
    .padding(2)
  }
}

@Component
export struct PaginationBar {
  @Prop page: number = 1;
  @Prop pageSize: number = 20;
  @Prop total: number = 0;
  onPageChange: (p: number, ps: number) => void = () => {};

  private totalPages(): number {
    return Math.max(1, Math.ceil(this.total / this.pageSize));
  }

  build() {
    Row({ space: 8 }) {
      DmButton({ text: '上一页', btnSize: 'sm', disabled: this.page <= 1, onTap: () => this.onPageChange(this.page - 1, this.pageSize) })
      Text(`${this.page} / ${this.totalPages()}`).fontSize(13).fontColor(Theme.TEXT_SUB)
      DmButton({ text: '下一页', btnSize: 'sm', disabled: this.page >= this.totalPages(), onTap: () => this.onPageChange(this.page + 1, this.pageSize) })
      Text(`共 ${this.total} 条`).fontSize(12).fontColor(Theme.TEXT_MUTED)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .margin({ top: 12 })
  }
}

@Component
export struct CenterLoader {
  build() {
    Column() {
      LoadingProgress().width(36).height(36).color(Theme.PRIMARY)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
