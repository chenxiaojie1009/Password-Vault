import dayjs from 'dayjs';
import { Tooltip } from 'antd';

export default function ActivityChart({ data }: { data: number[] }) {
  const today = dayjs();
  const ceiling = Math.max(1, Math.ceil(Math.max(...data) / 4)) * 4;
  const points = data.map((value, i) => ({
    value, x: i * 100 / Math.max(1, data.length - 1), y: 100 - value / ceiling * 100,
    label: today.subtract(data.length - 1 - i, 'day').format('MM/DD'),
  }));
  const line = points.map(({x,y}, i) => (i ? 'L' : 'M') + x + ',' + y).join(' ');
  return (
    <div className="activity-plot">
      {[0,1,2,3,4].map(i => (
        <div key={i} className="activity-grid" style={{ bottom: i * 25 + '%' }}><span>{ceiling * i / 4}</span></div>
      ))}
      <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
        <defs>
          <linearGradient id="trend-area" x1="0" x2="0" y1="0" y2="1">
            <stop stopColor="#14b8a6" stopOpacity=".25" />
            <stop offset="1" stopColor="#14b8a6" stopOpacity=".015" />
          </linearGradient>
        </defs>
        <path d={line + ' L100 100 L0 100Z'} fill="url(#trend-area)" />
        <path d={line} fill="none" stroke="#07998b" strokeWidth="2.5" strokeLinejoin="round" vectorEffect="non-scaling-stroke" />
      </svg>
      {points.map(({x,y,value,label},i) => (
        <div className="activity-day" key={label} style={{ left: x + '%' }}>
          <Tooltip title={label + ' · ' + value + ' 次操作'} trigger={['hover', 'focus', 'click']}>
            <button aria-label={label + ' 操作 ' + value + ' 次'} style={{ top:y + '%' }} />
          </Tooltip>
          <span>{i === data.length - 1 ? '今天' : label}</span>
        </div>
      ))}
    </div>
  );
}
