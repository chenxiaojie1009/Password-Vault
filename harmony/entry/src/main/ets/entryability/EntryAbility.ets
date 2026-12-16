/**
 * 应用入口 — 初始化存储、文件工具、全局状态、网络层
 */
import { UIAbility, AbilityConstant, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import * as storage from '../data/storage';
import { initFileUtil } from '../common/fileutil';
import { initAppState } from '../common/appstate';
import { initBase } from '../net/api';

const DOMAIN = 0x0001;
const TAG = 'DeviceManager';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    // 设置全屏沉浸式状态栏
    const win = await windowStage.getMainWindow();
    win.setWindowSystemBarProperties({
      statusBarContentColor: '#FFFFFF',
      navigationBarContentColor: '#1e293b',
    });
    win.setWindowLayoutFullScreen(true);

    // 初始化各模块
    try {
      await storage.initStorage(this.context);
      initFileUtil(this.context);
      await initBase();
      await initAppState();
    } catch (e) {
      hilog.error(DOMAIN, TAG, '初始化失败: %{public}s', String(e));
    }

    windowStage.loadContent('pages/LoginPage', (err: BusinessError) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '加载登录页失败: %{public}s', JSON.stringify(err));
      }
    });
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onDestroy');
  }
}
