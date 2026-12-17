export default function Brand({ compact = false }: { compact?: boolean }) {
  return (
    <span className="brand">
      <svg width="36" height="40" viewBox="0 0 36 40" fill="none" aria-hidden="true">
        <path d="M18 1 34 7v11c0 10-7 17-16 21C9 35 2 28 2 18V7z" fill="#49e2c8" />
        <path d="M18 6 7 10v8q0 10 11 16 11-6 11-16v-8z" fill="#0a3740" />
        <path d="M18 12a5 5 0 0 0-2 9.6L15 27h6l-1-5.4A5 5 0 0 0 18 12" fill="#7ef8de" />
      </svg>
      {!compact && <span>设备管理器<small>DEVICE MANAGER</small></span>}
    </span>
  );
}
