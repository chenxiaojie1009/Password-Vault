import type { ThemeConfig } from 'antd';

/** 全局主题：与 index.css 中的设计令牌保持一致 */
export const appTheme: ThemeConfig = {
  token: {
    colorPrimary: '#008477',
    colorLink: '#008477',
    colorInfo: '#008477',
    colorSuccess: '#069577',
    colorWarning: '#f59e0b',
    colorError: '#ef4444',
    colorTextBase: '#142f3d',
    colorBgLayout: '#f5f8fa',
    borderRadius: 8,
    borderRadiusLG: 12,
    borderRadiusSM: 8,
    controlHeight: 36,
    fontSize: 14,
    fontFamily:
      "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'PingFang SC', 'Microsoft YaHei', sans-serif",
    motionDurationMid: '0.18s',
    motionDurationSlow: '0.28s',
    motionEaseOutBack: 'cubic-bezier(0.22, 1, 0.36, 1)',
    boxShadow: '0 6px 18px rgba(15, 23, 42, 0.08), 0 2px 6px rgba(15, 23, 42, 0.04)',
    boxShadowSecondary: '0 18px 44px rgba(30, 41, 82, 0.14), 0 6px 16px rgba(30, 41, 82, 0.06)',
  },
  components: {
    Card: {
      borderRadiusLG: 12,
      headerFontSize: 15,
      headerBg: 'transparent',
      boxShadowTertiary: '0 1px 3px rgba(15,23,42,0.06), 0 1px 2px rgba(15,23,42,0.04)',
    },
    Table: {
      headerBg: 'rgba(248, 250, 252, 0.9)',
      headerColor: '#64748b',
      rowHoverBg: 'transparent',
      cellPaddingBlock: 13,
      borderColor: '#eaeef6',
      headerBorderRadius: 12,
    },
    Layout: {
      headerBg: 'rgba(255,255,255,0.82)',
      bodyBg: 'transparent',
      siderBg: 'transparent',
      headerHeight: 62,
      headerPadding: '0 20px',
    },
    Menu: {
      darkItemBg: 'transparent',
      darkSubMenuItemBg: 'transparent',
      darkItemSelectedBg: '#086b66',
      darkItemHoverBg: 'rgba(255,255,255,0.08)',
      itemBorderRadius: 8,
      itemHeight: 44,
      itemMarginInline: 12,
    },
    Modal: {
      borderRadiusLG: 18,
    },
    Button: {
      primaryShadow: '0 2px 3px rgba(0,92,82,0.12)',
      fontWeight: 500,
    },
    Input: {
      activeShadow: '0 0 0 3px rgba(0,132,119,0.14)',
      hoverBorderColor: '#58b9ab',
      activeBorderColor: '#008477',
    },
    Select: {
      optionSelectedBg: 'rgba(0,132,119,0.1)',
    },
    Segmented: {
      itemSelectedBg: '#ffffff',
      trackBg: 'rgba(100,116,139,0.08)',
    },
    Tabs: {
      inkBarColor: '#008477',
    },
    Pagination: {
      borderRadius: 8,
    },
    Tag: {
      borderRadiusSM: 6,
    },
    Progress: {
      defaultColor: '#008477',
    },
    Tooltip: {
      borderRadius: 8,
    },
  },
};

export default appTheme;
