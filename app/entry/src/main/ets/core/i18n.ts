// 轻量 i18n：按系统语言选择中文/英文；t(zh) 返回当前语言的文本，支持 {0}{1} 占位
import { i18n } from '@kit.LocalizationKit';

let lang: string = 'zh';

export function initI18n(): void {
  try {
    const sys = i18n.System.getSystemLanguage();
    lang = sys.toLowerCase().indexOf('zh') === 0 ? 'zh' : 'en';
  } catch (e) {
    lang = 'zh';
  }
}

export function currentLang(): string {
  return lang;
}

let EN: Record<string, string> = {};

export function setTranslations(map: Record<string, string>): void {
  EN = map;
}

export function t(zh: string, ...args: (string | number)[]): string {
  let s = zh;
  if (lang === 'en' && EN[zh] !== undefined) {
    s = EN[zh];
  }
  for (let i = 0; i < args.length; i++) {
    s = s.replace('{' + i + '}', args[i].toString());
  }
  return s;
}
