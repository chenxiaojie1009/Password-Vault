import { useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { Button, Spin } from 'antd';
import { ArrowLeftOutlined } from '@ant-design/icons';
import DeviceModal from '../components/DeviceModal';

/** 详情独立路由：窄屏盖住侧栏和列表，宽屏仍可回到并列列表。 */
export default function DeviceDetailPage() {
  const { id } = useParams();
  const navigate = useNavigate();
  const detailId = Number(id);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const before = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    document.documentElement.dataset.detailMode = 'single';
    return () => { document.body.style.overflow = before; };
  }, []);

  if (!Number.isFinite(detailId) || detailId <= 0) return null;

  return (
    <>
      <div className="detail-route">
        <div className="detail-route-bar">
          <Button icon={<ArrowLeftOutlined />} onClick={() => navigate('/devices')}>返回设备列表</Button>
        </div>
        <DeviceModal
          open
          detailId={detailId}
          editId={null}
          onLoaded={() => setLoading(false)}
          onClose={() => navigate('/devices')}
        />
      </div>
      {loading && <Spin fullscreen className="detail-modal-spinner" />}
    </>
  );
}
