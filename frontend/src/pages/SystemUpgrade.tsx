import { useEffect, useRef, useState } from 'react';
import { Alert, Button, Modal, Progress, Spin, Typography, Upload, message } from 'antd';
import {
  ArrowRightOutlined, CheckCircleFilled, CloudUploadOutlined, DesktopOutlined,
  FileZipOutlined, LoadingOutlined, ReloadOutlined, SafetyCertificateOutlined,
} from '@ant-design/icons';
import api from '../api/client';
import { getErrorMessage } from '../utils';
import { PageHeader, SectionCard } from '../components/ui';
import './upgrade.css';

interface Job {
  id: string;
  target: string;
  previous: string;
  phase: 'backup' | 'preparing' | 'restarting' | 'checking' | 'rollback' | 'rolled_back' | 'failed' | 'success';
  message: string;
  updated_at: string;
}

interface UpgradeInfo {
  current_version: string;
  frozen: boolean;
  base_dir: string;
  applying: boolean;
  job: Job | null;
  staged: null | {
    version: string;
    changelog: string;
    sha256?: string;
    size_bytes: number;
    uploaded_at: string;
  };
}

const steps = [
  ['上传升级包', '检查程序文件和版本信息'],
  ['备份数据', '保存数据库和附件快照'],
  ['替换程序', '保留原程序并重启服务'],
  ['验证版本', '检查服务是否正常响应'],
];

export default function SystemUpgrade() {
  const [info, setInfo] = useState<UpgradeInfo | null>(null);
  const [refresh, setRefresh] = useState(0);
  const [error, setError] = useState('');
  const [upload, setUpload] = useState<number | null>(null);
  const [pending, setPending] = useState(false);
  const [confirm, setConfirm] = useState(false);
  const [offline, setOffline] = useState(false);
  const [completed, setCompleted] = useState(false);
  const expected = useRef<Job | null>(null);
  const busy = pending || !!info?.applying || upload !== null;
  const job = info?.job;
  const staged = info?.staged;
  const reload = () => setRefresh(n => n + 1);

  useEffect(() => {
    const controller = new AbortController();
    let timer: number;
    const started = Date.now();
    const poll = async () => {
      try {
        const { data } = await api.get<UpgradeInfo>('/upgrade/info', { timeout: 5000, signal: controller.signal });
        if (controller.signal.aborted) return;
        setError('');
        setOffline(false);
        setInfo(data);
        if (!data.applying) {
          const requested = expected.current;
          if (requested) {
            expected.current = null;
            if (data.job?.id !== requested.id) {
              setError('升级记录已变化，请核对当前版本和升级日志。');
            } else if (data.job.phase === 'success') {
              if (data.current_version === requested.target) setCompleted(true);
              else setError('服务已恢复，但运行版本与目标不符。请检查升级日志。');
            }
          }
          return;
        }
        expected.current = data.job;
      } catch (err) {
        if (controller.signal.aborted) return;
        if (!expected.current) {
          setError(getErrorMessage(err, '无法获取升级状态，请检查服务并刷新。'));
          return;
        }
        setOffline(true);
      }
      if (Date.now() - started > 300000) {
        setError('尚未确认升级结果。请刷新状态，或在运行目录查看 upgrade/upgrade.log。');
        return;
      }
      timer = window.setTimeout(poll, 1800);
    };
    void poll();
    return () => {
      controller.abort();
      window.clearTimeout(timer);
    };
  }, [refresh]);

  const handleUpload = async (file: File): Promise<false> => {
    if (!/\.zip$/i.test(file.name) || file.size > 300 * 1024 * 1024) {
      setError('请选择不超过 300 MB 的 ZIP 升级包。');
      return false;
    }
    const fd = new FormData();
    fd.append('file', file);
    setUpload(0);
    setError('');
    try {
      await api.post('/upgrade/upload', fd, {
        timeout: 300000,
        onUploadProgress: ({ loaded, total }) => setUpload(Math.min(100, Math.round(100 * loaded / (total || file.size)))),
      });
      reload();
    } catch (err) {
      setError(getErrorMessage(err, '上传失败，请检查升级包并重试。'));
    } finally {
      setUpload(null);
    }
    return false;
  };

  const changePackage = async (apply: boolean) => {
    setConfirm(false);
    setPending(true);
    setError('');
    try {
      if (apply) {
        const { data } = await api.post<{ job: Job }>('/upgrade/apply', null, { params: { sha256: staged?.sha256 } });
        expected.current = data.job;
        setInfo(prev => prev && { ...prev, applying: true, staged: null, job: data.job });
      } else {
        await api.post('/upgrade/cancel');
        message.success('已移除待升级包');
      }
      reload();
    } catch (err) {
      setError(getErrorMessage(err, '操作未确认，请刷新状态后再试。'));
    } finally {
      setPending(false);
    }
  };

  const step = info?.applying
    ? (offline || job?.phase === 'restarting' ? 2 : job?.phase === 'checking' ? 3 : 1)
    : staged ? 1 : 0;
  const verified = job?.phase === 'success' && info?.current_version === job.target;
  const reinstall = info?.current_version === staged?.version;

  return (
    <>
      <PageHeader title="系统升级" subtitle="管理当前版本和升级包"
        extra={<Button icon={<ReloadOutlined />} onClick={reload} disabled={pending || upload !== null}>刷新状态</Button>} />
      {error && <Alert type="error" showIcon message={error} style={{ marginBottom: 16 }} />}
      {!info ? (!error && <div className="page-loading"><Spin />正在读取版本信息</div>) : (
        <div className="upgrade-layout">
          <div className="upgrade-main">
            <section className="release-banner">
              <div className="release-emblem"><DesktopOutlined /></div>
              <div>
                <div>当前版本</div>
                <strong>v{info.current_version}</strong>
              </div>
              <span className="release-env">{info.frozen ? 'Windows 独立版' : '开发模式'}</span>
            </section>
            {!info.frozen && <Alert showIcon type="info" message="开发模式可以上传和校验升级包。请在打包后的 Windows 程序中执行升级。" />}
            {job && !info.applying && !staged && (
              <Alert showIcon type={verified ? 'success' : 'warning'}
                message={verified ? '上次升级已完成' : '上次升级未完成'}
                description={<div className="job-note">{job.updated_at.replace('T', ' ')} · {verified || job.phase !== 'success' ? job.message : '当前版本与升级目标不符'}
                  {!verified && <div>详细记录保存在 upgrade/upgrade.log</div>}</div>} />
            )}
            <SectionCard title={info.applying ? '正在升级' : staged ? '确认升级包' : '上传升级包'} icon={<FileZipOutlined />}>
              {info.applying ? (
                <div className="upgrade-progress" role="status">
                  <Spin size="large" />
                  <h3>{offline ? '等待服务重新连接' : job?.message || '正在处理升级'}</h3>
                  <p>目标版本 v{job?.target} · 服务恢复后自动核对版本</p>
                </div>
              ) : staged ? (
                <div className="staged-file">
                  <div className="version-change">v{info.current_version} <ArrowRightOutlined /> <b>v{staged.version}</b></div>
                  <p>{(staged.size_bytes / 1048576).toFixed(1)} MB · {staged.uploaded_at} 上传</p>
                  {staged.changelog && <div className="change-notes">{staged.changelog}</div>}
                  {staged.sha256 ? <div className="hash-note">程序 SHA-256 <Typography.Text copyable>{staged.sha256}</Typography.Text></div>
                    : <Alert type="warning" message="旧版暂存文件缺少校验信息，请移除后重新上传。" />}
                  {job?.phase === 'failed' && job.target === staged.version && <Alert type="error" message={job.message} />}
                  <div className="release-actions">
                    <Button type="primary" loading={pending} disabled={!info.frozen || !staged.sha256} onClick={() => setConfirm(true)}>
                      {reinstall ? '重新安装' : '开始升级'}
                    </Button>
                    <Button disabled={busy} onClick={() => void changePackage(false)}>移除升级包</Button>
                  </div>
                </div>
              ) : (
                <Upload.Dragger accept=".zip" maxCount={1} multiple={false} showUploadList={false} disabled={busy}
                  beforeUpload={handleUpload} className="upgrade-drop">
                  <div className="drop-content">
                    <CloudUploadOutlined />
                    {upload === null ? (
                      <><h3>将 ZIP 升级包拖到这里</h3><p>最大 300 MB</p><span className="choose-package">选择文件</span></>
                    ) : (
                      <><h3>{upload === 100 ? '正在校验文件' : '正在上传升级包'}</h3><Progress percent={upload} status="active" /></>
                    )}
                  </div>
                </Upload.Dragger>
              )}
              <p className="package-hint"><SafetyCertificateOutlined /> 仅使用可信来源的升级包。ZIP 根目录应包含 DeviceManager.exe 和 version.json。</p>
            </SectionCard>
          </div>
          <aside>
            <SectionCard title="升级流程">
              <ol className="upgrade-steps">
                {steps.map(([title, desc], i) => (
                  <li key={title} className={i < step ? 'done' : i === step ? 'active' : ''}>
                    <span>{i < step ? <CheckCircleFilled /> : i === step && busy ? <LoadingOutlined /> : i + 1}</span>
                    <div><b>{title}</b><p>{desc}</p></div>
                  </li>
                ))}
              </ol>
              <div className="install-dir">运行目录<Typography.Text copyable>{info.base_dir}</Typography.Text></div>
            </SectionCard>
          </aside>
        </div>
      )}
      <Modal title={reinstall ? '确认重新安装当前版本？' : '确认升级到 v' + staged?.version + '？'}
        open={confirm} onCancel={() => setConfirm(false)} onOk={() => void changePackage(true)} okText="确认并重启">
        系统会先备份数据库和附件，然后重启服务。重启期间所有用户会短暂断开连接，请确认已保存工作。
      </Modal>
      <Modal open={completed} title="升级完成" closable={false} footer={<Button type="primary" onClick={() => window.location.reload()}>加载新版界面</Button>}>
        已确认服务运行在 v{info?.current_version}。刷新后即可使用新版界面。
      </Modal>
    </>
  );
}
