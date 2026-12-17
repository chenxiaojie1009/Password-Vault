import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Form, Input, Button, Typography, message, Modal, Tooltip, Checkbox } from 'antd';
import {
  UserOutlined, LockOutlined, SafetyCertificateOutlined, ThunderboltOutlined,
  KeyOutlined, ArrowRightOutlined,
} from '@ant-design/icons';
import api from '../api/client';
import { generatePassword, getErrorMessage } from '../utils';
import PasswordStrengthMeter from '../components/PasswordStrengthMeter';

import Brand from '../components/Brand';
import VaultArt from '../components/VaultArt';
import './login.css';

const { Text } = Typography;

export default function Login() {
  const [loading, setLoading] = useState(false);
  const [changePwdOpen, setChangePwdOpen] = useState(false);
  const [loginUser, setLoginUser] = useState({ username: '', display_name: '' });
  const [form] = Form.useForm();
  const [changePwdForm] = Form.useForm();
  const navigate = useNavigate();
  const newPwd = Form.useWatch('new_password', changePwdForm);

  const doLogin = async (values: { username: string; password: string; remember?: boolean }) => {
    setLoading(true);
    try {
      const res = await api.post('/auth/login', values);
      const data = res.data;
      localStorage.setItem('token', data.access_token);
      localStorage.setItem(
        'user',
        JSON.stringify({ username: data.username, display_name: data.display_name, role: data.role }),
      );
      if (values.remember) localStorage.setItem('remembered_username', data.username);
      else localStorage.removeItem('remembered_username');

      if (data.must_change_password) {
        setLoginUser({ username: data.username, display_name: data.display_name });
        setChangePwdOpen(true);
      } else {
        message.success('欢迎回来，' + (data.display_name || data.username));
        navigate('/');
      }
    } catch (err) {
      message.error(getErrorMessage(err, '登录失败'));
    } finally {
      setLoading(false);
    }
  };

  const handleChangePassword = async (values: { old_password: string; new_password: string }) => {
    try {
      await api.post('/auth/change-password', values);
      message.success('密码修改成功，请重新登录');
      setChangePwdOpen(false);
      localStorage.removeItem('token');
      localStorage.removeItem('user');
      form.resetFields();
    } catch (err) {
      message.error(getErrorMessage(err, '修改失败'));
    }
  };

  return (
    <>
      <main className="login-view">
        <section className="login-visual">
          <Brand />
          <div className="login-scene">
            <VaultArt />
            <h2>内网设备与凭据管理</h2>
            <p>密码加密存储<span />设备分级授权<span />操作审计</p>
          </div>
        </section>
        <section className="login-panel">
          <div className="login-content">
            <div className="login-mobile"><Brand /></div>
            <h1>欢迎回来</h1>
            <p>登录设备管理器，访问你的工作台</p>
            <Form name="login" form={form} onFinish={doLogin} layout="vertical" size="large" requiredMark={false}
              initialValues={{ remember: true, username: localStorage.getItem('remembered_username') || '' }}>
              <Form.Item label="用户名" name="username" rules={[{ required: true, message: '请输入用户名' }]}>
                <Input prefix={<UserOutlined />} placeholder="请输入用户名" autoComplete="username" />
              </Form.Item>
              <Form.Item label="密码" name="password" rules={[{ required: true, message: '请输入密码' }]}>
                <Input.Password prefix={<LockOutlined />} placeholder="请输入密码" autoComplete="current-password" />
              </Form.Item>
              <Form.Item name="remember" valuePropName="checked">
                <Checkbox>记住用户名</Checkbox>
              </Form.Item>
              <Button type="primary" htmlType="submit" loading={loading} block
                icon={loading ? undefined : <ArrowRightOutlined />} iconPosition="end">登录</Button>
            </Form>
            <div className="login-note"><SafetyCertificateOutlined />首次登录后，请按提示修改默认密码</div>
          </div>
        </section>
      </main>

      <Modal
        title="首次登录 — 修改密码"
        open={changePwdOpen}
        closable={false}
        footer={null}
        width={420}
      >
        <div style={{ marginBottom: 16 }}>
          <Text>
            欢迎 <strong>{loginUser.display_name || loginUser.username}</strong>，首次登录请修改默认密码：
          </Text>
        </div>
        <Form onFinish={handleChangePassword} form={changePwdForm} layout="vertical">
          <Form.Item name="old_password" label="当前密码" rules={[{ required: true, message: '请输入当前密码' }]}>
            <Input.Password prefix={<KeyOutlined />} placeholder="当前密码" />
          </Form.Item>
          <Form.Item
            name="new_password"
            label={
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                新密码
                <Tooltip title="生成强密码">
                  <Button
                    size="small"
                    type="link"
                    icon={<ThunderboltOutlined />}
                    style={{ padding: 0 }}
                    onClick={() => {
                      const pwd = generatePassword();
                      changePwdForm.setFieldValue('new_password', pwd);
                      changePwdForm.setFieldValue('confirm', pwd);
                    }}
                  />
                </Tooltip>
              </span>
            }
            rules={[
              { required: true, min: 6, message: '至少6位' },
              ({ getFieldValue }) => ({
                validator(_, value) {
                  if (!value || value !== getFieldValue('old_password')) return Promise.resolve();
                  return Promise.reject(new Error('新密码不能与旧密码相同'));
                },
              }),
            ]}
          >
            <Input.Password prefix={<LockOutlined />} placeholder="输入新密码（至少6位）" />
          </Form.Item>
          <PasswordStrengthMeter password={newPwd || ''} />
          <Form.Item
            name="confirm"
            dependencies={['new_password']}
            label="确认新密码"
            style={{ marginTop: 14 }}
            rules={[
              { required: true },
              ({ getFieldValue }) => ({
                validator(_, value) {
                  if (!value || getFieldValue('new_password') === value) return Promise.resolve();
                  return Promise.reject(new Error('两次密码不一致'));
                },
              }),
            ]}
          >
            <Input.Password prefix={<LockOutlined />} placeholder="再次输入新密码" />
          </Form.Item>
          <Button type="primary" htmlType="submit" block className="gradient-btn">
            确认修改
          </Button>
        </Form>
      </Modal>
    </>
  );
}
