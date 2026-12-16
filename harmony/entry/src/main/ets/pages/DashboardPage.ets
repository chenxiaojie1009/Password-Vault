/**
 * 数据概览仪表盘 — 与前端 Dashboard.tsx 对齐
 */
import { Theme } from '../components/theme';
import { DmButton, DmTag, EmptyState, PageHeader, CenterLoader } from '../components/base';
import { DonutChart, DonutSlice, StatCard } from '../components/charts';
import { ToastUtil } from '../components/dialog';
import { getDashboard, getWeakPasswords } from '../net/api';
import { getErrorMessage, relativeTime } from '../common/utils';
import { TYPE_HEX, CHART_FALLBACK_HEX, TYPE_COLORS, STAT_GRADIENTS } from '../common/constants';
import type { DashboardData, WeakAccount, RecentLog } from '../common/types';
import { MainFrame, PageKey } from '../components/MainFrame';

interface QuickAction {
  key: string;
  title: string;
  desc: string;
  icon: string;
  grad: string;
  to: PageKey;
  show: boolean;
}

@Component
export struct DashboardPage {
  @State data: DashboardData | null = null;
  @State loading: boolean = true;
  @State loadError: boolean = false;
  @State weakOpen: boolean = false;
  @State weakLoading: boolean = false;
  @State weakItems: WeakAccount[] = [];
  @State weakTotal: number = 0;
  onNavigate: (p: PageKey) => void = () => {};
  @Prop role: string = 'viewer';
  private revealAllowed: boolean = false;
  private isAdmin: boolean = false;

  setRole(r: string): void {
    this.role = r;
    this.isAdmin = r === 'admin';
    this.revealAllowed = r === 'admin' || r === 'operator';
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.loadError = false;
    try {
      this.data = await getDashboard();
    } catch (e) {
      this.loadError = true;
      ToastUtil.error(getErrorMessage(e, '统计数据加载失败'));
    } finally {
      this.loading = false;
    }
  }

  aboutToAppear(): void {
    this.load();
  }

  private greeting(): string {
    const h = new Date().getHours();
    if (h < 6) return '凌晨好';
    if (h < 11) return '早上好';
    if (h < 14) return '中午好';
    if (h < 18) return '下午好';
    return '晚上好';
  }

  private today(): string {
    const d = new Date();
    const p = (n: number): string => n < 10 ? '0' + n : '' + n;
    return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
  }

  private typeEntries(): [string, number][] {
    const stats = this.data?.type_stats || {};
    return Object.keys(stats).map((k: string): [string, number] => [k, stats[k]]).sort((a: [string, number], b: [string, number]) => b[1] - a[1]);
  }

  private totalDevices(): number {
    return this.data?.device_count || 0;
  }

  private weakCount(): number {
    return this.data?.weak_password_count || 0;
  }

  private weekly(): number[] {
    return this.data?.weekly_logs || [];
  }

  private quickActions(): QuickAction[] {
    const items: QuickAction[] = [
      { key: 'new', title: '添加设备', desc: '录入新的设备与账号密码', icon: '➕', grad: STAT_GRADIENTS.blue, to: PageKey.Devices, show: true },
      { key: 'history', title: '密码历史', desc: '查看历次改密记录与旧密码', icon: '🕐', grad: STAT_GRADIENTS.cyan, to: PageKey.History, show: true },
      { key: 'audit', title: '审计日志', desc: '登录与操作行为全程留痕', icon: '📋', grad: STAT_GRADIENTS.mint, to: PageKey.Audit, show: this.isAdmin },
      { key: 'backup', title: '备份与还原', desc: '手动备份或回滚历史数据', icon: '💾', grad: STAT_GRADIENTS.candy, to: PageKey.Backup, show: this.isAdmin },
      { key: 'upgrade', title: '系统升级', desc: '上传升级包并自动重启', icon: '🚀', grad: STAT_GRADIENTS.sunset, to: PageKey.Upgrade, show: this.isAdmin },
    ];
    return items.filter((a: QuickAction) => a.show);
  }

  private async openWeakPasswords(): Promise<void> {
    if (!this.revealAllowed) {
      ToastUtil.info('当前账号没有查看密码的权限，请联系管理员处理弱密码账户');
      return;
    }
    this.weakOpen = true;
    this.weakLoading = true;
    try {
      const res = await getWeakPasswords(100);
      this.weakItems = res.items || [];
      this.weakTotal = res.total || 0;
    } catch (e) {
      this.weakItems = [];
      this.weakTotal = 0;
      ToastUtil.error(getErrorMessage(e, '获取弱密码列表失败'));
    } finally {
      this.weakLoading = false;
    }
  }

  private donutData(): DonutSlice[] {
    return this.typeEntries().map((entry: [string, number], i: number): DonutSlice => {
      const label: string = entry[0];
      const value: number = entry[1];
      return { label: label, value: value, color: TYPE_HEX[label] || CHART_FALLBACK_HEX[i % CHART_FALLBACK_HEX.length] };
    });
  }

  build() {
    if (this.loading) {
      Column() {
        PageHeader({ icon: '📊', title: '数据概览', subtitle: '正在加载统计数据…' })
        ForEach([0, 1, 2, 3], () => {
          Column() { }.height(120).borderRadius(Theme.RADIUS_LG).backgroundColor('#f1f5f9').margin({ bottom: 12 })
        })
      }
    } else {
      Column({ space: 12 }) {
        PageHeader({ icon: '📊', title: '数据概览', subtitle: '设备与账号集中管理总览' })

        if (this.loadError) {
          Row() {
            Text('统计数据加载失败，请检查服务或网络后重试').fontSize(13).fontColor(Theme.ERROR).layoutWeight(1)
            DmButton({ text: '重试', btnSize: 'sm', onTap: () => { this.load(); } })
          }
          .width('100%').padding(12).borderRadius(Theme.RADIUS_MD).backgroundColor('#fef2f2')
        }

        // 问候 Hero
        Column() {
          Row() {
            Column() {
              Text(`${this.greeting()}，${this.role === 'admin' ? '管理员' : ''}`)
                .fontSize(20).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
              Text(`${this.today()} · 服务运行中`).fontSize(13).fontColor(Theme.TEXT_SUB).margin({ top: 6 })
            }
            .layoutWeight(1)
            Row({ space: 8 }) {
              DmButton({ text: '添加设备', type: 'primary', btnSize: 'sm', onTap: () => this.onNavigate(PageKey.Devices) })
              DmButton({ text: '密码历史', btnSize: 'sm', onTap: () => this.onNavigate(PageKey.History) })
            }
          }
        }
        .width('100%').padding(18).borderRadius(Theme.RADIUS_LG).backgroundColor(Theme.BG_CARD).shadow(Theme.SHADOW)

        // 弱密码提醒
        if (this.weakCount() > 0) {
          Row({ space: 12 }) {
            Text('⚠️').fontSize(20)
            Column() {
              Text(`发现 ${this.weakCount()} 个弱密码账户`).fontSize(14).fontWeight(FontWeight.Medium)
              Text('建议尽快改为强密码（至少 8 位，包含大小写字母、数字与特殊字符）').fontSize(12).fontColor(Theme.TEXT_SUB).margin({ top: 2 })
            }.layoutWeight(1)
            DmButton({ text: this.revealAllowed ? '查看并处理' : '联系管理员', btnSize: 'sm', onTap: () => { this.openWeakPasswords(); } })
          }
          .width('100%').padding(14).borderRadius(Theme.RADIUS_MD)
          .backgroundColor('rgba(245,158,11,0.1)').border({ width: 1, color: 'rgba(245,158,11,0.32)' })
        }

        // 统计卡片
        Row() {
          ForEach(this.stats(), (s: StatItem) => {
            StatCard({
              title: s.title,
              value: s.value,
              icon: s.icon,
              gradient: s.gradient,
              hint: s.hint,
              onTap: s.onTap
            })
          })
        }
        .width('100%')

        // 类型分布 + 最近活动
        Row({ space: 12 }) {
          // 类型分布
          Column({ space: 10 }) {
            Text('设备类型分布').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
            if (this.typeEntries().length === 0) {
              EmptyState({ icon: '🖥️', title: '暂无设备', desc: '添加第一台设备后，这里会显示类型分布' })
            } else {
              Row({ space: 16 }) {
                DonutChart({ data: this.donutData(), chartSize: 150, centerValue: this.totalDevices().toString(), centerLabel: '台设备' })
                Column() {
                  ForEach(this.typeEntries(), (entry: [string, number], i: number) => {
                    Row({ space: 8 }) {
                      Column().width(8).height(8).borderRadius(2).backgroundColor(TYPE_HEX[entry[0]] || CHART_FALLBACK_HEX[i % CHART_FALLBACK_HEX.length])
                      DmTag({ text: entry[0], color: TYPE_COLORS[entry[0]] || '#94a3b8' })
                      Row().layoutWeight(1).height(6).borderRadius(3).backgroundColor('#e2e8f0')
                      Text(`${entry[1]} 台`).fontSize(12.5).fontColor(Theme.TEXT_SUB)
                    }
                    .width('100%').padding({ top: 5, bottom: 5 })
                  })
                }
                .layoutWeight(1)
              }
            }
          }
          .layoutWeight(1).padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)

          // 最近活动
          Column({ space: 10 }) {
            Text('最近活动').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%')
            if (!this.isAdmin) {
              EmptyState({ icon: '🛡️', title: '仅管理员可查看操作日志', desc: '' })
            } else if (!this.data || this.data.recent_logs.length === 0) {
              EmptyState({ icon: '📋', title: '暂无操作记录', desc: '' })
            } else {
              ForEach(this.data.recent_logs.slice(0, 7), (log: RecentLog) => {
                Row({ space: 10 }) {
                  Text('●').fontSize(10).fontColor(Theme.PRIMARY)
                  Column() {
                    Text(log.username).fontSize(13.5).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT)
                    Text(log.detail).fontSize(12).fontColor(Theme.TEXT_SUB).maxLines(1)
                  }.layoutWeight(1)
                  Text(relativeTime(log.created_at)).fontSize(11).fontColor(Theme.TEXT_MUTED)
                }
                .width('100%').padding({ top: 6, bottom: 6 })
              })
            }
          }
          .layoutWeight(1.2).padding(16).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)
        }
        .width('100%')

        // 快捷操作
        if (this.quickActions().length > 0) {
          Text('快捷操作').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT).width('100%').margin({ top: 4 })
          Row() {
            ForEach(this.quickActions(), (a: QuickAction) => {
              Column({ space: 6 }) {
                Text(a.icon).fontSize(20).width(42).height(42).textAlign(TextAlign.Center).borderRadius(13).linearGradient({ angle: 135, colors: [[a.grad.split(',')[0], 0], [a.grad.split(',')[1], 1]] })
                Text(a.title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(Theme.TEXT)
                Text(a.desc).fontSize(11).fontColor(Theme.TEXT_MUTED).maxLines(1)
              }
              .layoutWeight(1).padding(14).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW)
              .onClick(() => this.onNavigate(a.to))
            })
          }
          .width('100%')
        }

        // 弱密码明细弹窗
        if (this.weakOpen) {
          this.WeakModal()
        }
      }
      .width('100%')
    }
  }

  private stats(): StatItem[] {
    const d = this.data;
    const lastLog = d?.recent_logs?.[0];
    return [
      { title: '设备总数', value: d?.device_count ?? 0, icon: '🖥️', gradient: STAT_GRADIENTS.blue, hint: `${this.typeEntries().length} 种类型${d?.network_device_count ? ` · ${d.network_device_count} 台涉网` : ''}`, onTap: () => this.onNavigate(PageKey.Devices) },
      { title: '账号总数', value: d?.account_count ?? 0, icon: '🔑', gradient: STAT_GRADIENTS.mint, hint: d ? `平均 ${(d.account_count / Math.max(1, d.device_count)).toFixed(1)} 个/台` : '暂无账号', onTap: () => this.onNavigate(PageKey.Devices) },
      { title: '用户总数', value: d?.user_count ?? 0, icon: '👥', gradient: STAT_GRADIENTS.sunset, hint: '管理员/运维/编辑/查看', onTap: this.isAdmin ? () => this.onNavigate(PageKey.Users) : () => {} },
      { title: '今日操作', value: d?.today_logs ?? 0, icon: '📋', gradient: STAT_GRADIENTS.candy, hint: lastLog ? `最近 ${relativeTime(lastLog.created_at)}` : '今日暂无操作', onTap: this.isAdmin ? () => this.onNavigate(PageKey.Audit) : () => {} },
    ];
  }

  @Builder
  WeakModal() {
    Stack() {
      Column() { }.width('100%').height('100%').backgroundColor('rgba(0,0,0,0.4)').onClick(() => { this.weakOpen = false; })
      Column({ space: 12 }) {
        Text(`弱密码账户（${this.weakTotal}）`).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.TEXT)
        Text('仅展示已解密并完成强度评分的账户，不返回密码明文').fontSize(12).fontColor(Theme.TEXT_SUB)
        if (this.weakLoading) {
          CenterLoader()
        } else {
          Scroll() {
            Column() {
              ForEach(this.weakItems, (w: WeakAccount) => {
                Row({ space: 10 }) {
                  Column() {
                    Text(w.device_name).fontSize(13).fontWeight(FontWeight.Medium)
                    Text(w.account_name).fontSize(12).fontColor(Theme.TEXT_MUTED)
                  }.layoutWeight(1)
                  DmTag({ text: w.level === 'weak' ? '弱' : w.level === 'fair' ? '一般' : '良好', color: w.level === 'weak' ? Theme.ERROR : w.level === 'fair' ? Theme.WARNING : Theme.PRIMARY })
                  Text(w.feedback).fontSize(11).fontColor(Theme.TEXT_MUTED).maxLines(1).layoutWeight(1)
                  DmButton({ text: '去处理', btnSize: 'sm', onTap: () => { this.weakOpen = false; this.onNavigate(PageKey.Devices); } })
                }
                .width('100%').padding(10).borderRadius(Theme.RADIUS_SM).backgroundColor('#f8fafc')
              })
            }
          }
          .height(300)
        }
      }
      .width('80%').padding(22).backgroundColor(Theme.BG_CARD).borderRadius(Theme.RADIUS_LG).shadow(Theme.SHADOW_LG)
    }
    .width('100%').height('100%').position({ x: 0, y: 0 })
  }
}

interface StatItem {
  title: string;
  value: number;
  icon: string;
  gradient: string;
  hint: string;
  onTap: () => void;
}
