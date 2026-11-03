"""生成双机互备用的共享 TLS 证书。

客户端只通过浮动地址访问服务，所以证书的 SAN 必须覆盖浮动地址；
程序自动生成的自签名证书只覆盖本机地址，不含浮动地址，手机会报名称不匹配。
本脚本复用后端自己的证书生成代码，产出的格式与程序自签名证书完全一致。

用法（在装有 Python + cryptography 的机器上执行，即构建 DeviceManager.exe 的那台）：
    python make-ha-cert.py --vip 192.168.1.50 ^
        --node 192.168.1.10 --node 192.168.1.11 ^
        --hostname dm-a --hostname dm-b ^
        --out D:\\DMHA\\tls

产物：
    <out>\\server.crt   PEM 证书
    <out>\\server.key   PEM 私钥

把这两个文件复制到两台服务器的同一路径，然后执行：
    .\\install-ha.ps1 -TlsCertFile <out>\\server.crt -TlsKeyFile <out>\\server.key
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BACKEND = os.path.abspath(os.path.join(HERE, "..", "..", "backend"))

sys.path.insert(0, BACKEND)

try:
    import tls_bootstrap
except ImportError as exc:
    print(f"无法导入后端证书模块（{BACKEND}）：{exc}", file=sys.stderr)
    print("请先执行：pip install -r backend/requirements.txt", file=sys.stderr)
    raise SystemExit(1)


def main():
    parser = argparse.ArgumentParser(description="生成双机互备共享 TLS 证书")
    parser.add_argument("--vip", required=True, help="对外浮动地址，例如 192.168.1.50")
    parser.add_argument("--node", action="append", default=[],
                        help="两台服务器的真实 IP，可重复指定")
    parser.add_argument("--hostname", action="append", default=[],
                        help="两台服务器的主机名，可重复指定")
    parser.add_argument("--out", required=True, help="输出目录")
    args = parser.parse_args()

    hosts = {"127.0.0.1", "::1", "localhost", args.vip}
    hosts.update(args.node)
    hosts.update(args.hostname)
    hosts = sorted(h for h in hosts if h)

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)
    cert_path = os.path.join(out_dir, "server.crt")
    key_path = os.path.join(out_dir, "server.key")

    tls_bootstrap._generate(cert_path, key_path, hosts)

    print("证书已生成：")
    print(f"  证书  {cert_path}")
    print(f"  私钥  {key_path}")
    print("覆盖地址：")
    for h in hosts:
        print(f"  - {h}")
    print()
    print(f"证书 SHA-256 指纹（手机首次连接时核对）：")
    print(f"  {tls_bootstrap.fingerprint_of(cert_path)}")
    print()
    print("下一步：把这两个文件复制到两台服务器的 D:\\DMHA\\tls\\，再执行 install-ha.ps1。")


if __name__ == "__main__":
    main()
