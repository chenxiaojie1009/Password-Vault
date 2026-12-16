/**
 * 密码强度组件 — 与前端 PasswordStrengthMeter 对齐
 */
import { Theme } from './theme';
import { evaluatePasswordStrength } from '../common/password';
import type { PasswordStrength } from '../common/types';

@Component
export struct PasswordStrengthMeter {
  @Prop password: string = '';

  private info(): PasswordStrength {
    return evaluatePasswordStrength(this.password);
  }

  private filled(): number {
    const s = this.info().score;
    if (s <= 1) return 1;
    if (s === 2) return 2;
    if (s === 3) return 3;
    return 4;
  }

  build() {
    if (this.password.length === 0) {
      Blank().height(0)
    } else {
      Column({ space: 10 }) {
        Row({ space: 12 }) {
          ProgressRing({ percent: this.info().score * 20, ringSize: 64, color: this.info().color }) {
            Text(this.info().label).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.info().color)
          }
          Column({ space: 6 }) {
            Row({ space: 4 }) {
              ForEach([0, 1, 2, 3], (i: number) => {
                Row()
                  .width(0)
                  .height(0)
                  .borderRadius(2)
                  .backgroundColor(i < this.filled() ? this.info().color : '#e2e8f0')
                  .layoutWeight(1)
                  .height(6)
              })
            }
            .width('100%')
            Text(`密码强度：${this.info().label}`).fontSize(12.5).fontColor(this.info().color).fontWeight(FontWeight.Medium)
            if (this.info().feedback) {
              Text(this.info().feedback).fontSize(11.5).fontColor(Theme.TEXT_MUTED).lineHeight(1.5)
            }
          }
          .layoutWeight(1)
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(Theme.RADIUS_MD)
      .backgroundColor('#f8fafc')
      .border({ width: 1, color: Theme.LINE })
    }
  }
}

@Component
export struct ProgressRing {
  @Prop percent: number = 0;
  @Prop ringSize: number = 64;
  @Prop color: string = Theme.PRIMARY;
  @Prop thickness: number = 7;
  @BuilderParam content: () => void;

  build() {
    Stack() {
      // 背景环
      Progress({ value: 100, total: 100, type: ProgressType.Ring })
        .width(this.ringSize)
        .height(this.ringSize)
        .style({ strokeWidth: this.thickness })
        .color('#e2e8f0')
      // 进度环
      Progress({ value: this.percent, total: 100, type: ProgressType.Ring })
        .width(this.ringSize)
        .height(this.ringSize)
        .style({ strokeWidth: this.thickness })
        .color(this.color)
      this.content()
    }
    .width(this.ringSize)
    .height(this.ringSize)
  }
}

@Component
export struct StatCard {
  @Prop title: string = '';
  @Prop value: number = 0;
  @Prop icon: string = '📊';
  @Prop gradient: string = Theme.PRIMARY_GRADIENT;
  @Prop hint: string = '';
  @Prop delay: number = 0;
  onTap: () => void = () => {};

  private gradColors(): [ResourceColor, number][] {
    const parts: string[] = this.gradient.split(',');
    const a: string = parts.length > 0 ? parts[0] : '#3b82f6';
    const b: string = parts.length > 1 ? parts[1] : '#8b5cf6';
    return [[a, 0], [b, 1]];
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.icon)
          .fontSize(22)
          .width(44)
          .height(44)
          .textAlign(TextAlign.Center)
          .borderRadius(Theme.RADIUS_MD)
          .linearGradient({ angle: 135, colors: this.gradColors() })
        Blank()
      }
      .width('100%')
      Text(this.value.toString()).fontSize(28).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
      Text(this.title).fontSize(13).fontColor(Theme.TEXT_SUB)
      if (this.hint) {
        Text(this.hint).fontSize(11.5).fontColor(Theme.TEXT_MUTED).maxLines(1)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Theme.BG_CARD)
    .borderRadius(Theme.RADIUS_LG)
    .shadow(Theme.SHADOW)
    .alignItems(HorizontalAlign.Start)
    .onClick(() => this.onTap())
  }
}

@Component
export struct DonutChart {
  @Prop data: DonutSlice[] = [];
  @Prop chartSize: number = 160;
  @Prop centerValue: string = '';
  @Prop centerLabel: string = '';

  build() {
    Stack() {
      // 简化：用多段环表示，中心显示总数
      Progress({ value: 100, total: 100, type: ProgressType.Ring })
        .width(this.chartSize)
        .height(this.chartSize)
        .style({ strokeWidth: 12 })
        .color('#e2e8f0')
      Column({ space: 2 }) {
        Text(this.centerValue).fontSize(22).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        Text(this.centerLabel).fontSize(11).fontColor(Theme.TEXT_MUTED)
      }
    }
    .width(this.chartSize)
    .height(this.chartSize)
  }
}

export interface DonutSlice {
  label: string;
  value: number;
  color: string;
}

@Component
export struct Sparkline {
  @Prop data: number[] = [];
  @Prop color: string = Theme.PRIMARY;
  @Prop lineWidth: number = 120;
  @Prop lineHeight: number = 32;

  private max(): number {
    if (this.data.length === 0) return 1;
    return Math.max(...this.data, 1);
  }

  build() {
    if (this.data.length === 0) {
      Blank().width(this.lineWidth).height(this.lineHeight)
    } else {
      // ArkUI 无原生折线，用柱状条近似
      Row({ space: 2 }) {
        ForEach(this.data, (v: number) => {
          Column()
            .width(0)
            .layoutWeight(1)
            .height(Math.max(2, (v / this.max()) * this.lineHeight))
            .borderRadius(1)
            .backgroundColor(this.color)
        })
      }
      .width(this.lineWidth)
      .height(this.lineHeight)
      .alignItems(VerticalAlign.Bottom)
    }
  }
}
