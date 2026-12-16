/**
 * 文件工具 — 保存下载的二进制数据到应用沙箱，供用户保存/分享
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

let appContext: common.UIAbilityContext | null = null;

export function initFileUtil(context: common.UIAbilityContext): void {
  appContext = context;
}

/** 应用文件目录 */
export function filesDir(): string {
  if (!appContext) {
    return '';
  }
  return appContext.filesDir;
}

/** 把 ArrayBuffer 写入沙箱文件，返回路径 */
export function saveToSandbox(data: ArrayBuffer, filename: string): string {
  if (!appContext) {
    throw new Error('文件工具未初始化');
  }
  const dir = appContext.filesDir + '/downloads';
  try {
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir);
    }
  } catch (e) {
    fs.mkdirSync(dir);
  }
  const path = dir + '/' + filename;
  const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, data);
  } finally {
    fs.closeSync(file);
  }
  return path;
}

/** 读取文件为 base64 字符串（用于上传） */
export function readFileBase64(path: string): string {
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  try {
    const stat = fs.statSync(path);
    const buf = new ArrayBuffer(stat.size);
    fs.readSync(file.fd, buf);
    const helper = new util.Base64Helper();
    return helper.encodeToStringSync(new Uint8Array(buf));
  } finally {
    fs.closeSync(file);
  }
}

/** 取文件名（不含路径） */
export function baseName(path: string): string {
  const idx = path.lastIndexOf('/');
  return idx >= 0 ? path.substring(idx + 1) : path;
}
