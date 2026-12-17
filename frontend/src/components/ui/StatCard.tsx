import type { ReactNode } from 'react';
import { ArrowRightOutlined } from '@ant-design/icons';
import AnimatedNumber from './AnimatedNumber';

interface Props {
  title: string;
  value: number;
  icon: ReactNode;
  hint: string;
  delay: number;
  onClick?: () => void;
}

export default function StatCard({ title, value, icon, hint, delay, onClick }: Props) {
  const content = (
    <>
      <span className="metric-icon">{icon}</span>
      <span className="metric-title">{title}</span>
      <AnimatedNumber value={value} className="stat-value" />
      <span className="metric-hint">{hint}</span>
      {onClick && <ArrowRightOutlined className="metric-arrow" />}
    </>
  );
  const style = { animationDelay: delay + 'ms' };
  return onClick
    ? <button className="metric" style={style} onClick={onClick}>{content}</button>
    : <div className="metric" style={style}>{content}</div>;
}
