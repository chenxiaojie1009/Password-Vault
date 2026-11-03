import { ProgressRing } from './ui';
import { evaluatePasswordStrength } from '../utils';

const levelMeta: Record<string, { percent: number; filled: number }> = {
  weak: { percent: 22, filled: 1 },
  fair: { percent: 48, filled: 2 },
  good: { percent: 74, filled: 3 },
  strong: { percent: 100, filled: 4 },
};

/** 密码强度：环形进度 + 分段强度条 + 改进建议（本地评分，实时无请求） */
export default function PasswordStrengthMeter({ password }: { password: string }) {
  if (!password) return null;
  const info = evaluatePasswordStrength(password);
  const meta = levelMeta[info.level] || levelMeta.weak;

  return (
    <div
      style={{
        display: 'flex',
        alignItems: 'center',
        gap: 16,
        padding: '12px 14px',
        borderRadius: 14,
        background: 'rgba(100,116,139,0.06)',
        border: '1px solid var(--line)',
        animation: 'scaleIn .3s cubic-bezier(0.22,1,0.36,1) both',
      }}
    >
      <ProgressRing percent={meta.percent} size={68} thickness={7} color={info.color}>
        <span style={{ fontSize: 15, fontWeight: 700, color: info.color }}>{info.label}</span>
      </ProgressRing>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div className="seg-bar">
          {[0, 1, 2, 3].map((i) => (
            <span key={i}>
              {i < meta.filled && (
                <i style={{ background: info.color, animationDelay: `${i * 60}ms` }} />
              )}
            </span>
          ))}
        </div>
        <div style={{ fontSize: 12.5, color: info.color, marginTop: 9, fontWeight: 600 }}>
          密码强度：{info.label}
        </div>
        {info.feedback && (
          <div style={{ fontSize: 12, color: 'var(--text-muted)', marginTop: 2, lineHeight: 1.5 }}>
            {info.feedback}
          </div>
        )}
      </div>
    </div>
  );
}