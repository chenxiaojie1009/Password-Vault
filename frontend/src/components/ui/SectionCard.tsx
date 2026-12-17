import type { ReactNode } from 'react';
import { Card } from 'antd';
import type { CardProps } from 'antd';

interface Props extends CardProps {
  icon?: ReactNode;
  title: ReactNode;
  extra?: ReactNode;
  bodyStyle?: React.CSSProperties;
}

/** 带图标的分区卡片 */
export default function SectionCard({ icon, title, extra, bodyStyle, children, ...rest }: Props) {
  return (
    <Card
      className="glass-card top-sheen"
      {...rest}
      title={
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 9 }}>
          {icon && <span className="section-icon">{icon}</span>}
          {title}
        </span>
      }
      extra={extra}
      styles={{ ...(rest.styles || {}), body: { paddingTop: 14, ...bodyStyle } }}
    >
      {children}
    </Card>
  );
}
