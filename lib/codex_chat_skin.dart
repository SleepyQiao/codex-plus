import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'codex_theme.dart';

enum ChatSkin {
  skin1,
  skin2,
  skin3,
  dreamMidnightAurora,
  dreamSakuraDawn,
  dreamAmberDusk,
  dreamForestMist,
  dreamCyberNeon,
  dreamRomanticRose;

  String get packageId => switch (this) {
        ChatSkin.skin1 => 'zhao-xin',
        ChatSkin.skin2 => 'lanting-ink-yasuo',
        ChatSkin.skin3 => 'skin-3',
        ChatSkin.dreamMidnightAurora => 'midnight-aurora',
        ChatSkin.dreamSakuraDawn => 'sakura-dawn',
        ChatSkin.dreamAmberDusk => 'amber-dusk',
        ChatSkin.dreamForestMist => 'forest-mist',
        ChatSkin.dreamCyberNeon => 'cyber-neon',
        ChatSkin.dreamRomanticRose => 'romantic-rose',
      };

  String get label => switch (this) {
        ChatSkin.skin1 => '赤焰战场·赵信',
        ChatSkin.skin2 => '皮肤 2',
        ChatSkin.skin3 => '皮肤 3',
        ChatSkin.dreamMidnightAurora => '午夜极光',
        ChatSkin.dreamSakuraDawn => '樱粉晨曦',
        ChatSkin.dreamAmberDusk => '琥珀黄昏',
        ChatSkin.dreamForestMist => '森野薄雾',
        ChatSkin.dreamCyberNeon => '赛博霓虹',
        ChatSkin.dreamRomanticRose => '桥本有菜',
      };

  String get description => switch (this) {
        ChatSkin.skin1 => '赤焰战场',
        ChatSkin.skin2 => '半透明墨绿色',
        ChatSkin.skin3 => '顶部工具栏',
        ChatSkin.dreamMidnightAurora => '极光渐变',
        ChatSkin.dreamSakuraDawn => '柔粉渐变',
        ChatSkin.dreamAmberDusk => '暖金渐变',
        ChatSkin.dreamForestMist => '森野渐变',
        ChatSkin.dreamCyberNeon => '霓虹渐变',
        ChatSkin.dreamRomanticRose => '人物柔光',
      };

  String get backgroundColor => switch (this) {
        ChatSkin.skin1 => '#100708',
        ChatSkin.skin2 => 'rgba(10, 74, 58, 0.42)',
        ChatSkin.skin3 => 'transparent',
        ChatSkin.dreamMidnightAurora => '#0a0e1a',
        ChatSkin.dreamSakuraDawn => '#fdf3f5',
        ChatSkin.dreamAmberDusk => '#17110c',
        ChatSkin.dreamForestMist => '#0d1a16',
        ChatSkin.dreamCyberNeon => '#07070d',
        ChatSkin.dreamRomanticRose => '#1f1418',
      };

  String get swatchColor => switch (this) {
        ChatSkin.skin1 => '#e65a3f',
        ChatSkin.skin2 => '#0a4a3a',
        ChatSkin.skin3 => '#64748b',
        ChatSkin.dreamMidnightAurora => '#2de1c2',
        ChatSkin.dreamSakuraDawn => '#f0607a',
        ChatSkin.dreamAmberDusk => '#ffb347',
        ChatSkin.dreamForestMist => '#7fd1b9',
        ChatSkin.dreamCyberNeon => '#16e0ff',
        ChatSkin.dreamRomanticRose => '#f08aa3',
      };

  bool get isDreamSkin => switch (this) {
        ChatSkin.skin1 ||
        ChatSkin.dreamMidnightAurora ||
        ChatSkin.dreamSakuraDawn ||
        ChatSkin.dreamAmberDusk ||
        ChatSkin.dreamForestMist ||
        ChatSkin.dreamCyberNeon ||
        ChatSkin.dreamRomanticRose =>
          true,
        _ => false,
      };

  String? get dreamAssetPath => switch (this) {
        ChatSkin.skin1 => 'assets/dream_skins/zhao-xin.jpg',
        ChatSkin.dreamMidnightAurora =>
          'assets/dream_skins/midnight-aurora.jpg',
        ChatSkin.dreamSakuraDawn => 'assets/dream_skins/sakura-dawn.jpg',
        ChatSkin.dreamAmberDusk => 'assets/dream_skins/amber-dusk.jpg',
        ChatSkin.dreamForestMist => 'assets/dream_skins/forest-mist.jpg',
        ChatSkin.dreamCyberNeon => 'assets/dream_skins/cyber-neon.jpg',
        ChatSkin.dreamRomanticRose => 'assets/dream_skins/romantic-rose.jpg',
        _ => null,
      };

  String? get dreamThemeAssetPath => switch (this) {
        ChatSkin.skin1 => 'assets/dream_skins/zhao-xin.theme.json',
        ChatSkin.dreamMidnightAurora =>
          'assets/dream_skins/midnight-aurora.theme.json',
        ChatSkin.dreamSakuraDawn => 'assets/dream_skins/sakura-dawn.theme.json',
        ChatSkin.dreamAmberDusk => 'assets/dream_skins/amber-dusk.theme.json',
        ChatSkin.dreamForestMist => 'assets/dream_skins/forest-mist.theme.json',
        ChatSkin.dreamCyberNeon => 'assets/dream_skins/cyber-neon.theme.json',
        ChatSkin.dreamRomanticRose =>
          'assets/dream_skins/romantic-rose.theme.json',
        _ => null,
      };

  int get dreamPackageRevision => switch (this) {
        // Bump when built-in Skin 1 metadata/assets must overwrite an
        // already-seeded portable package.
        ChatSkin.skin1 => 3,
        ChatSkin.dreamMidnightAurora ||
        ChatSkin.dreamSakuraDawn ||
        ChatSkin.dreamAmberDusk ||
        ChatSkin.dreamForestMist ||
        ChatSkin.dreamCyberNeon =>
          3,
        _ => 1,
      };
}

class CodexChatSkinException implements Exception {
  const CodexChatSkinException(
    this.message, {
    this.endpointUnavailable = false,
  });

  final String message;
  final bool endpointUnavailable;

  @override
  String toString() => message;
}

class CodexChatSkinScripts {
  static const styleId = 'follow-codex-chat-skin';
  static const topbarId = 'follow-codex-skin-three-topbar';
  static const topbarObserverKey = '__followCodexSkinThreeObserver';
  static const topbarSelectionKey = '__followCodexSkinThreeSelection';
  static const personalDialogId = 'follow-codex-skin-three-person-dialog';
  static const dreamRootClass = 'follow-codex-dream-skin';
  static const dreamArtId = 'follow-codex-dream-skin-art';
  static const dreamObserverKey = '__followCodexDreamSkinObserver';
  static const dreamDataAttribute = 'data-follow-codex-dream-skin';
  // Removes styles injected by the reverted renderer before applying any
  // FollowCodex-owned skin. It does not install or retain that renderer.
  static const legacyDreamSkinCleanup = '''
  window.__CODEX_DREAM_SKIN_DISABLED__ = true;
  window.__CODEX_DREAM_SKIN_STATE__?.cleanup?.();
  document.documentElement.classList.remove('codex-dream-skin');
  document.getElementById('codex-dream-skin-style')?.remove();
  document.getElementById('codex-dream-skin-chrome')?.remove();
  delete window.__CODEX_DREAM_SKIN_STATE__;
''';

  static String applyTheme(CodexThemeMode themeMode) {
    final mode = themeMode.configValue;
    final isDark = themeMode == CodexThemeMode.dark;
    return '''
(() => {
  const root = document.documentElement;
  const mode = ${jsonEncode(mode)};
  const dark = ${jsonEncode(isDark)};
  root.classList.toggle('electron-dark', dark);
  root.classList.toggle('electron-light', !dark);
  root.style.colorScheme = mode;
  return { applied: true, theme: mode };
})()
''';
  }

  static String apply(
    ChatSkin skin, {
    String? dreamBackgroundDataUri,
  }) {
    if (skin == ChatSkin.skin3) {
      return _applySkinThree();
    }
    if (skin.isDreamSkin) {
      return _applyDreamSkin(
        skin,
        dreamBackgroundDataUri: dreamBackgroundDataUri,
      );
    }
    final css = skin == ChatSkin.skin1
        ? '''
/* FollowCodex owns only this Skin-1 surface palette. */
html {
  --follow-codex-pink-base: rgb(255 142 172 / 34%);
  --follow-codex-pink-raised: rgb(255 245 248 / 82%);
  --follow-codex-pink-input: rgb(255 250 252 / 90%);
  --follow-codex-pink-hover: rgb(255 216 227 / 76%);
  --follow-codex-pink-border: rgb(221 123 151 / 24%);
  --background-primary: var(--follow-codex-pink-base);
  --background-secondary: var(--follow-codex-pink-raised);
  --surface-primary: var(--follow-codex-pink-base);
  --surface-secondary: var(--follow-codex-pink-raised);
}
main, [role="main"], [data-testid="chat-container"], [data-testid="conversation-panel"] {
  background-color: var(--follow-codex-pink-base) !important;
}
main.main-surface,
main.main-surface .app-shell-main-content-frame,
main.main-surface [class~="bg-token-main-surface-primary"] {
  background: var(--follow-codex-pink-base) !important;
  border-color: var(--follow-codex-pink-border) !important;
}
main.main-surface .thread-scroll-container .bg-gradient-to-t.from-token-main-surface-primary {
  background-image: linear-gradient(
    to top,
    var(--follow-codex-pink-base),
    rgb(255 142 172 / 0%)
  ) !important;
}
main article,
main [role="article"],
main [data-slot="card"],
main [data-testid*="card" i],
main [data-testid*="attachment" i],
main [data-testid*="file" i],
main [data-testid*="change" i],
main .bg-card,
main .bg-background,
[role="dialog"],
[role="menu"],
[role="listbox"] {
  background-color: var(--follow-codex-pink-raised) !important;
  border-color: var(--follow-codex-pink-border) !important;
}
.composer-surface-chrome,
main textarea,
main input:not([type="checkbox"]):not([type="radio"]),
[role="dialog"] textarea,
[role="dialog"] input:not([type="checkbox"]):not([type="radio"]) {
  background-color: var(--follow-codex-pink-input) !important;
  border-color: var(--follow-codex-pink-border) !important;
}
main article:hover,
main [role="article"]:hover,
main [data-slot="card"]:hover,
main [data-testid*="card" i]:hover,
main [data-testid*="attachment" i]:hover,
main [data-testid*="file" i]:hover,
main [data-testid*="change" i]:hover {
  background-color: var(--follow-codex-pink-hover) !important;
}
'''
        : '''
/* FollowCodex owns only this style element. */
main, [role="main"], [data-testid="chat-container"], [data-testid="conversation-panel"] {
  background-color: ${skin.backgroundColor} !important;
}
''';
    return '''
(() => {
  const id = ${jsonEncode(styleId)};
  const topbarId = ${jsonEncode(topbarId)};
  const observerKey = ${jsonEncode(topbarObserverKey)};
  const dialogId = ${jsonEncode(personalDialogId)};
  const dreamRootClass = ${jsonEncode(dreamRootClass)};
  const dreamArtId = ${jsonEncode(dreamArtId)};
  const dreamObserverKey = ${jsonEncode(dreamObserverKey)};
  const dreamDataAttribute = ${jsonEncode(dreamDataAttribute)};
  $legacyDreamSkinCleanup
  document.getElementById(topbarId)?.remove();
  document.getElementById(dialogId)?.remove();
  window[observerKey]?.disconnect?.();
  delete window[observerKey];
  delete window[${jsonEncode(topbarSelectionKey)}];
  document.documentElement.classList.remove(dreamRootClass);
  document.documentElement.removeAttribute(dreamDataAttribute);
  document.getElementById(dreamArtId)?.remove();
  window[dreamObserverKey]?.disconnect?.();
  delete window[dreamObserverKey];
  let style = document.getElementById(id);
  if (!style) {
    style = document.createElement('style');
    style.id = id;
    document.head.appendChild(style);
  }
  style.textContent = ${jsonEncode(css)};
  return { applied: true, targetCount: document.querySelectorAll('main, [role="main"], [data-testid="chat-container"], [data-testid="conversation-panel"]').length };
})()
''';
  }

  static String applyExternalCss(String css) => '''
(() => {
  $legacyDreamSkinCleanup
  document.getElementById('$styleId')?.remove();
  const style = document.createElement('style');
  style.id = '$styleId';
  style.textContent = ${jsonEncode(css)};
  document.head.appendChild(style);
  return { applied: true, externalPackage: true };
})()
''';

  static String _dreamSkinCss(
    ChatSkin skin, {
    required String? dreamBackgroundDataUri,
  }) {
    final gradient = switch (skin) {
      ChatSkin.skin1 => '''
radial-gradient(ellipse 64% 70% at 72% 42%, rgb(230 90 63 / 36%), transparent 76%),
radial-gradient(ellipse 52% 58% at 28% 76%, rgb(190 47 36 / 30%), transparent 82%),
linear-gradient(135deg, #100708, #24100f)''',
      ChatSkin.dreamMidnightAurora => '''
radial-gradient(ellipse 62% 62% at 72% 28%, rgb(45 225 194 / 50%), transparent 100%),
radial-gradient(ellipse 55% 55% at 90% 62%, rgb(123 108 255 / 42%), transparent 100%),
radial-gradient(ellipse 50% 50% at 55% 85%, rgb(31 109 255 / 30%), transparent 100%),
linear-gradient(135deg, #0a0e1a, #0d1730)''',
      ChatSkin.dreamSakuraDawn => '''
radial-gradient(ellipse 64% 64% at 72% 26%, rgb(255 143 166 / 50%), transparent 100%),
radial-gradient(ellipse 56% 56% at 92% 70%, rgb(255 200 145 / 44%), transparent 100%),
radial-gradient(ellipse 52% 52% at 54% 92%, rgb(211 168 236 / 40%), transparent 100%),
linear-gradient(135deg, #fbeaef, #f3d4e0)''',
      ChatSkin.dreamAmberDusk => '''
radial-gradient(ellipse 66% 66% at 76% 72%, rgb(255 179 71 / 50%), transparent 100%),
radial-gradient(ellipse 50% 50% at 90% 32%, rgb(255 122 69 / 40%), transparent 100%),
radial-gradient(ellipse 50% 50% at 50% 95%, rgb(255 210 122 / 32%), transparent 100%),
linear-gradient(135deg, #17110c, #2a1c10)''',
      ChatSkin.dreamForestMist => '''
radial-gradient(ellipse 62% 62% at 72% 30%, rgb(127 209 185 / 46%), transparent 100%),
radial-gradient(ellipse 52% 52% at 90% 66%, rgb(200 230 160 / 36%), transparent 100%),
radial-gradient(ellipse 50% 50% at 52% 90%, rgb(77 184 146 / 30%), transparent 100%),
linear-gradient(135deg, #0d1a16, #122a20)''',
      ChatSkin.dreamCyberNeon => '''
radial-gradient(ellipse 58% 58% at 70% 30%, rgb(22 224 255 / 50%), transparent 100%),
radial-gradient(ellipse 56% 56% at 92% 68%, rgb(255 45 149 / 50%), transparent 100%),
radial-gradient(ellipse 50% 50% at 50% 90%, rgb(177 77 255 / 36%), transparent 100%),
linear-gradient(135deg, #07070d, #0e0a1a)''',
      _ => throw ArgumentError.value(skin, 'skin', 'Expected a Dream Skin'),
    };
    final palette = switch (skin) {
      ChatSkin.skin1 => '''
  --follow-codex-dream-panel: #1c0c0c;
  --follow-codex-dream-panel-alt: #2a1010;
  --follow-codex-dream-text: #fff0e8;
  --follow-codex-dream-muted: #c8a39a;
  --follow-codex-dream-accent: #e65a3f;
  --follow-codex-dream-surface: rgb(16 7 8 / 64%);''',
      ChatSkin.dreamMidnightAurora => '''
  --follow-codex-dream-panel: #111a2e;
  --follow-codex-dream-panel-alt: #16233f;
  --follow-codex-dream-text: #eaf4ff;
  --follow-codex-dream-muted: #93a6c4;
  --follow-codex-dream-accent: #2de1c2;
  --follow-codex-dream-surface: rgb(10 14 26 / 58%);''',
      ChatSkin.dreamSakuraDawn => '''
  --follow-codex-dream-panel: #ffffff;
  --follow-codex-dream-panel-alt: #fff5f8;
  --follow-codex-dream-text: #3a2a30;
  --follow-codex-dream-muted: #9a8288;
  --follow-codex-dream-accent: #f0607a;
  --follow-codex-dream-surface: rgb(255 255 255 / 60%);''',
      ChatSkin.dreamAmberDusk => '''
  --follow-codex-dream-panel: #241a12;
  --follow-codex-dream-panel-alt: #31241a;
  --follow-codex-dream-text: #fff3e6;
  --follow-codex-dream-muted: #c4a888;
  --follow-codex-dream-accent: #ffb347;
  --follow-codex-dream-surface: rgb(23 17 12 / 60%);''',
      ChatSkin.dreamForestMist => '''
  --follow-codex-dream-panel: #14261e;
  --follow-codex-dream-panel-alt: #1b3328;
  --follow-codex-dream-text: #e8f5ee;
  --follow-codex-dream-muted: #94b3a4;
  --follow-codex-dream-accent: #7fd1b9;
  --follow-codex-dream-surface: rgb(13 26 22 / 60%);''',
      ChatSkin.dreamCyberNeon => '''
  --follow-codex-dream-panel: #12101f;
  --follow-codex-dream-panel-alt: #1a1630;
  --follow-codex-dream-text: #eafcff;
  --follow-codex-dream-muted: #8f93b8;
  --follow-codex-dream-accent: #16e0ff;
  --follow-codex-dream-surface: rgb(7 7 13 / 62%);''',
      _ => throw ArgumentError.value(skin, 'skin', 'Expected a Dream Skin'),
    };
    final art = dreamBackgroundDataUri != null
        ? 'url(${jsonEncode(dreamBackgroundDataUri)})'
        : gradient;
    return '''
/* FollowCodex owns this full-window Dream Skin adaptation only.
 * Palette/source: Fei-Away/Codex-Dream-Skin (MIT). */
html.$dreamRootClass {
  --follow-codex-dream-art: $art;
  --follow-codex-dream-bg: ${skin.backgroundColor};
$palette
  color-scheme: ${skin == ChatSkin.dreamSakuraDawn ? 'light' : 'dark'} !important;
}
html.$dreamRootClass body {
  background: var(--follow-codex-dream-bg) !important;
  color: var(--follow-codex-dream-text) !important;
}
#$dreamArtId {
  position: fixed;
  inset: 0;
  z-index: 0;
  pointer-events: none;
  background-image: var(--follow-codex-dream-art);
  background-attachment: fixed !important;
  background-position: center !important;
  background-size: cover !important;
  background-repeat: no-repeat !important;
  opacity: .98;
}
html.$dreamRootClass aside.app-shell-left-panel,
html.$dreamRootClass main.main-surface {
  position: relative !important;
  z-index: 1;
  color: var(--follow-codex-dream-text) !important;
}
html.$dreamRootClass aside.app-shell-left-panel {
  background: linear-gradient(180deg, color-mix(in srgb, var(--follow-codex-dream-panel) 72%, transparent), color-mix(in srgb, var(--follow-codex-dream-bg) 64%, transparent)) !important;
  border-color: color-mix(in srgb, var(--follow-codex-dream-accent) 26%, transparent) !important;
  backdrop-filter: blur(12px) saturate(108%) !important;
}
html.$dreamRootClass main.main-surface {
  isolation: isolate;
  background: linear-gradient(90deg, var(--follow-codex-dream-surface), color-mix(in srgb, var(--follow-codex-dream-surface) 36%, transparent)) !important;
  border-color: color-mix(in srgb, var(--follow-codex-dream-accent) 22%, transparent) !important;
  backdrop-filter: blur(2px) saturate(104%) !important;
}
html.$dreamRootClass main.main-surface [role="main"],
html.$dreamRootClass main.main-surface [data-testid="chat-container"],
html.$dreamRootClass main.main-surface [data-testid="conversation-panel"] {
  background: transparent !important;
  color: var(--follow-codex-dream-text) !important;
}
html.$dreamRootClass main.main-surface > header.app-header-tint {
  position: relative;
  z-index: 2;
  background: color-mix(in srgb, var(--follow-codex-dream-panel) 56%, transparent) !important;
  border-bottom-color: color-mix(in srgb, var(--follow-codex-dream-accent) 18%, transparent) !important;
  backdrop-filter: blur(12px) saturate(108%) !important;
}
html.$dreamRootClass .composer-surface-chrome {
  position: relative;
  z-index: 2;
  background: color-mix(in srgb, var(--follow-codex-dream-panel-alt) 70%, transparent) !important;
  border-color: color-mix(in srgb, var(--follow-codex-dream-accent) 30%, transparent) !important;
  box-shadow: 0 12px 28px color-mix(in srgb, var(--follow-codex-dream-bg) 36%, transparent) !important;
  backdrop-filter: blur(14px) saturate(108%) !important;
}
html.$dreamRootClass aside.app-shell-left-panel button:hover,
html.$dreamRootClass aside.app-shell-left-panel a:hover {
  background: color-mix(in srgb, var(--follow-codex-dream-accent) 13%, transparent) !important;
}
html.$dreamRootClass aside.app-shell-left-panel svg {
  color: var(--follow-codex-dream-muted) !important;
}
''';
  }

  static String _applyDreamSkin(
    ChatSkin skin, {
    required String? dreamBackgroundDataUri,
  }) {
    final css = _dreamSkinCss(
      skin,
      dreamBackgroundDataUri: dreamBackgroundDataUri,
    );
    return '''
(() => {
  $legacyDreamSkinCleanup
  const styleId = ${jsonEncode(styleId)};
  const topbarId = ${jsonEncode(topbarId)};
  const dialogId = ${jsonEncode(personalDialogId)};
  const topbarObserverKey = ${jsonEncode(topbarObserverKey)};
  const selectionKey = ${jsonEncode(topbarSelectionKey)};
  const rootClass = ${jsonEncode(dreamRootClass)};
  const artId = ${jsonEncode(dreamArtId)};
  const observerKey = ${jsonEncode(dreamObserverKey)};
  const dataAttribute = ${jsonEncode(dreamDataAttribute)};
  const cleanup = () => {
    document.documentElement.classList.remove(rootClass);
    document.documentElement.removeAttribute(dataAttribute);
    document.getElementById(artId)?.remove();
    document.getElementById(styleId)?.remove();
    window[observerKey]?.disconnect?.();
    delete window[observerKey];
  };
  cleanup();
  document.getElementById(topbarId)?.remove();
  document.getElementById(dialogId)?.remove();
  window[topbarObserverKey]?.disconnect?.();
  delete window[topbarObserverKey];
  delete window[selectionKey];
  document.documentElement.classList.add(rootClass);
  document.documentElement.setAttribute(dataAttribute, ${jsonEncode(skin.name)});
  const style = document.createElement('style');
  style.id = styleId;
  style.textContent = ${jsonEncode(css)};
  document.head.appendChild(style);
  const ensureArt = () => {
    const shell = document.querySelector('main.main-surface');
    const sidebar = document.querySelector('aside.app-shell-left-panel');
    const composer = document.querySelector('.composer-surface-chrome');
    if (!shell || !sidebar || !composer) return false;
    let art = document.getElementById(artId);
    if (!art) {
      art = document.createElement('div');
      art.id = artId;
      art.setAttribute('aria-hidden', 'true');
      art.setAttribute('role', 'presentation');
      document.body.prepend(art);
    }
    return true;
  };
  ensureArt();
  window[observerKey] = new MutationObserver(() => ensureArt());
  window[observerKey].observe(document.documentElement, { childList: true, subtree: true });
  return { applied: true, fullWindow: true, artPresent: Boolean(document.getElementById(artId)) };
})()
''';
  }

  static String restore() => '''
(() => {
  $legacyDreamSkinCleanup
  document.getElementById(${jsonEncode(topbarId)})?.remove();
  document.getElementById(${jsonEncode(personalDialogId)})?.remove();
  window[${jsonEncode(topbarObserverKey)}]?.disconnect?.();
  delete window[${jsonEncode(topbarObserverKey)}];
  delete window[${jsonEncode(topbarSelectionKey)}];
  document.documentElement.classList.remove(${jsonEncode(dreamRootClass)});
  document.documentElement.removeAttribute(${jsonEncode(dreamDataAttribute)});
  document.getElementById(${jsonEncode(dreamArtId)})?.remove();
  window[${jsonEncode(dreamObserverKey)}]?.disconnect?.();
  delete window[${jsonEncode(dreamObserverKey)}];
  document.getElementById(${jsonEncode(styleId)})?.remove();
  return { restored: true };
})()
''';

  static String _applySkinThree() {
    const css = '''
/* FollowCodex Skin 3 owns only this icon group. */
#follow-codex-skin-three-topbar {
  display: inline-flex;
  align-items: center;
  gap: 15px;
  user-select: none;
  white-space: nowrap;
}
#follow-codex-skin-three-topbar .follow-codex-skin-three-item {
  appearance: none;
  box-sizing: border-box;
  position: relative;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 28px;
  height: 28px;
  padding: 0;
  border: var(--follow-codex-native-button-border, 0);
  border-radius: var(--follow-codex-native-button-radius, 6px);
  color: var(--follow-codex-native-button-color, currentColor);
  background: transparent;
  box-shadow: var(--follow-codex-native-button-shadow, none);
  cursor: pointer;
  transition: var(--follow-codex-native-button-transition, background-color 120ms ease);
}
#follow-codex-skin-three-topbar .follow-codex-skin-three-item:hover,
#follow-codex-skin-three-topbar .follow-codex-skin-three-item:focus-visible,
#follow-codex-skin-three-topbar .follow-codex-skin-three-item.is-selected {
  background: var(--token-list-hover-background, color-mix(in srgb, var(--follow-codex-native-button-color, currentColor) 14%, transparent));
}
#follow-codex-skin-three-topbar .follow-codex-skin-three-item:active {
  background: var(--token-list-hover-background, color-mix(in srgb, var(--follow-codex-native-button-color, currentColor) 20%, transparent));
}
#follow-codex-skin-three-topbar .follow-codex-skin-three-item svg {
  width: 16px;
  height: 16px;
  stroke: currentColor;
  fill: none;
  stroke-width: 1.8;
  stroke-linecap: round;
  stroke-linejoin: round;
}
#follow-codex-skin-three-topbar .follow-codex-skin-three-item::after {
  position: absolute;
  z-index: 1;
  top: calc(100% + 8px);
  left: 50%;
  padding: 5px 8px;
  border: 1px solid var(--token-border-default, color-mix(in srgb, currentColor 18%, transparent));
  border-radius: var(--follow-codex-native-button-radius, 6px);
  color: var(--token-text-primary, var(--follow-codex-native-button-color, CanvasText));
  background: var(--token-main-surface-primary, var(--token-bg-elevated-primary, Canvas));
  box-shadow: 0 8px 18px color-mix(in srgb, currentColor 18%, transparent);
  content: attr(data-tooltip);
  font: 500 12px/1 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
  opacity: 0;
  pointer-events: none;
  transform: translate(-50%, -2px);
  transition: opacity 120ms ease, transform 120ms ease;
  visibility: hidden;
  white-space: nowrap;
}
#follow-codex-skin-three-topbar .follow-codex-skin-three-item:hover::after,
#follow-codex-skin-three-topbar .follow-codex-skin-three-item:focus-visible::after {
  opacity: 1;
  transform: translate(-50%, 0);
  visibility: visible;
}
#follow-codex-skin-three-person-dialog {
  position: fixed;
  inset: 0;
  z-index: 2147483646;
  display: grid;
  place-items: center;
  padding: 24px;
  background: color-mix(in srgb, var(--token-text-primary, currentColor) 24%, transparent);
}
#follow-codex-skin-three-person-dialog .follow-codex-skin-three-dialog-surface {
  box-sizing: border-box;
  width: min(420px, 100%);
  padding: 20px;
  border: 1px solid var(--token-border-default, color-mix(in srgb, currentColor 18%, transparent));
  border-radius: var(--follow-codex-native-button-radius, 12px);
  color: var(--token-text-primary, var(--follow-codex-native-button-color, CanvasText));
  background: var(--token-main-surface-primary, var(--token-bg-elevated-primary, Canvas));
  box-shadow: 0 20px 50px color-mix(in srgb, currentColor 24%, transparent);
  font: 400 14px/1.4 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
}
#follow-codex-skin-three-person-dialog h2 {
  margin: 0 0 18px;
  font-size: 16px;
  font-weight: bold;
  line-height: 22px;
}
#follow-codex-skin-three-person-dialog .follow-codex-skin-three-field {
  display: grid;
  gap: 7px;
  margin-top: 14px;
}
#follow-codex-skin-three-person-dialog label {
  color: var(--token-text-secondary, currentColor);
  font-size: 13px;
  font-weight: 500;
}
#follow-codex-skin-three-person-dialog input {
  box-sizing: border-box;
  width: 100%;
  height: 36px;
  padding: 0 10px;
  border: 1px solid var(--token-border-default, color-mix(in srgb, currentColor 24%, transparent));
  border-radius: calc(var(--follow-codex-native-button-radius, 8px) - 2px);
  outline: none;
  color: inherit;
  background: var(--token-main-surface-secondary, var(--token-bg-primary, transparent));
  font: inherit;
}
#follow-codex-skin-three-person-dialog input:focus {
  border-color: var(--token-border-focus, var(--token-text-link, currentColor));
  box-shadow: 0 0 0 2px color-mix(in srgb, var(--token-text-link, currentColor) 20%, transparent);
}
#follow-codex-skin-three-person-dialog .follow-codex-skin-three-dialog-actions {
  display: flex;
  justify-content: flex-end;
  gap: 8px;
  margin-top: 22px;
}
#follow-codex-skin-three-person-dialog button {
  appearance: none;
  height: 32px;
  padding: 0 12px;
  border: 1px solid var(--token-border-default, color-mix(in srgb, currentColor 18%, transparent));
  border-radius: var(--follow-codex-native-button-radius, 8px);
  color: inherit;
  background: transparent;
  cursor: pointer;
  font: 500 13px/1 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
  transition: var(--follow-codex-native-button-transition, background-color 120ms ease);
}
#follow-codex-skin-three-person-dialog button:hover {
  background: color-mix(in srgb, var(--follow-codex-native-button-color, currentColor) 12%, transparent);
}
#follow-codex-skin-three-person-dialog .follow-codex-skin-three-confirm {
  border-color: transparent;
  color: var(--token-button-primary-foreground, white);
  background: var(--token-button-primary-background, var(--token-text-link, #0b57d0));
}
#follow-codex-skin-three-person-dialog .follow-codex-skin-three-confirm:hover {
  background: var(--token-button-primary-background, var(--token-text-link, #0b57d0));
  filter: brightness(.94);
}
''';
    return '''
(() => {
  const styleId = ${jsonEncode(styleId)};
  const topbarId = ${jsonEncode(topbarId)};
  const observerKey = ${jsonEncode(topbarObserverKey)};
  const selectionKey = ${jsonEncode(topbarSelectionKey)};
  const dialogId = ${jsonEncode(personalDialogId)};
  const dreamRootClass = ${jsonEncode(dreamRootClass)};
  const dreamArtId = ${jsonEncode(dreamArtId)};
  const dreamObserverKey = ${jsonEncode(dreamObserverKey)};
  const dreamDataAttribute = ${jsonEncode(dreamDataAttribute)};
  $legacyDreamSkinCleanup
  document.getElementById(topbarId)?.remove();
  document.getElementById(dialogId)?.remove();
  delete window[selectionKey];
  document.documentElement.classList.remove(dreamRootClass);
  document.documentElement.removeAttribute(dreamDataAttribute);
  document.getElementById(dreamArtId)?.remove();
  window[dreamObserverKey]?.disconnect?.();
  delete window[dreamObserverKey];
  const icons = [
    ['profile', '个人', '个人账号', '<circle cx="12" cy="8" r="3.5"></circle><path d="M4.5 20c.8-3.4 3.5-5.2 7.5-5.2s6.7 1.8 7.5 5.2"></path>'],
    ['company', '公司', '中转账号', '<path d="M4 21V5.5c0-.8.7-1.5 1.5-1.5h9c.8 0 1.5.7 1.5 1.5V21"></path><path d="M16 9h2.5c.8 0 1.5.7 1.5 1.5V21"></path><path d="M8 8h3M8 12h3M8 16h3M12 21v-3h2v3"></path>'],
    ['sync', '记录同步', '同步对话记录', '<path d="M20 7v5h-5"></path><path d="M4 17v-5h5"></path><path d="M6.1 9a7 7 0 0 1 11.3-2.3L20 9M4 15l2.6 2.3A7 7 0 0 0 17.9 15"></path>'],
    ['pet', '宠物挂件', '宠物挂件', '<path d="M12 20.5c-4.5 0-7.5-2.2-7.5-5.5 0-2.4 1.6-4.2 3.6-4.2 1.4 0 2.2.9 3.9.9s2.5-.9 3.9-.9c2 0 3.6 1.8 3.6 4.2 0 3.3-3 5.5-7.5 5.5Z"></path><circle cx="7.4" cy="7.2" r="1.6"></circle><circle cx="11.2" cy="5.2" r="1.6"></circle><circle cx="15.2" cy="5.2" r="1.6"></circle><circle cx="18.6" cy="7.2" r="1.6"></circle>'],
  ];
  let style = document.getElementById(styleId);
  if (!style) {
    style = document.createElement('style');
    style.id = styleId;
    document.head.appendChild(style);
  }
  style.textContent = ${jsonEncode(css)};
  const findHeader = () => document.querySelector('header, [role="banner"], [data-testid="conversation-header"], [data-testid="chat-header"]');
  const isChatPage = (header) => Boolean(
    header &&
    document.querySelector('main, [role="main"]') &&
    document.querySelector('textarea, [contenteditable="true"]')
  );
  const nativeTaskActionsButton = (header) => Array.from(header.querySelectorAll('button, [role="button"]')).find((button) => {
    const label = [button.getAttribute('aria-label'), button.getAttribute('title'), button.textContent]
      .filter(Boolean).join(' ').trim().toLowerCase();
    return label.includes('task actions') || label.includes('任务操作') || label.includes('more') || label.includes('更多') || label.includes('ellipsis') || label === '...';
  });
  const inheritNativeButtonStyle = (bar, button) => {
    const nativeStyle = getComputedStyle(button);
    const set = (name, value) => bar.style.setProperty(name, value);
    set('--follow-codex-native-button-radius', nativeStyle.borderRadius);
    set('--follow-codex-native-button-color', nativeStyle.color);
    set('--follow-codex-native-button-border', nativeStyle.border);
    set('--follow-codex-native-button-shadow', nativeStyle.boxShadow);
    set('--follow-codex-native-button-transition', nativeStyle.transition);
  };
  const setSelected = (bar, selected) => {
    if (selected) {
      window[selectionKey] = selected;
    } else {
      delete window[selectionKey];
    }
    for (const button of bar.querySelectorAll('.follow-codex-skin-three-item')) {
      const isSelected = button.dataset.skinThreeAction === selected;
      button.classList.toggle('is-selected', isSelected);
      button.setAttribute('aria-pressed', String(isSelected));
    }
  };
  const removePersonalDialog = () => document.getElementById(dialogId)?.remove();
  const openPersonalDialog = () => {
    removePersonalDialog();
    const dialog = document.createElement('div');
    dialog.id = dialogId;
    const surface = document.createElement('section');
    surface.className = 'follow-codex-skin-three-dialog-surface';
    surface.setAttribute('role', 'dialog');
    surface.setAttribute('aria-modal', 'true');
    surface.setAttribute('aria-labelledby', dialogId + '-title');
    const title = document.createElement('h2');
    title.id = dialogId + '-title';
    title.textContent = 'Sub2Api中转配置';
    const baseUrlField = document.createElement('div');
    baseUrlField.className = 'follow-codex-skin-three-field';
    const baseUrlLabel = document.createElement('label');
    baseUrlLabel.textContent = 'Base URL';
    const baseUrlInput = document.createElement('input');
    baseUrlInput.type = 'url';
    baseUrlInput.autocomplete = 'off';
    baseUrlInput.spellcheck = false;
    baseUrlLabel.htmlFor = dialogId + '-base-url';
    baseUrlInput.id = baseUrlLabel.htmlFor;
    baseUrlField.append(baseUrlLabel, baseUrlInput);
    const tokenField = document.createElement('div');
    tokenField.className = 'follow-codex-skin-three-field';
    const tokenLabel = document.createElement('label');
    tokenLabel.textContent = 'Bearer Token';
    const tokenInput = document.createElement('input');
    tokenInput.type = 'password';
    tokenInput.autocomplete = 'off';
    tokenLabel.htmlFor = dialogId + '-bearer-token';
    tokenInput.id = tokenLabel.htmlFor;
    tokenField.append(tokenLabel, tokenInput);
    const actions = document.createElement('div');
    actions.className = 'follow-codex-skin-three-dialog-actions';
    const cancel = document.createElement('button');
    cancel.type = 'button';
    cancel.textContent = '取消';
    const confirm = document.createElement('button');
    confirm.type = 'button';
    confirm.className = 'follow-codex-skin-three-confirm';
    confirm.textContent = '确认';
    actions.append(cancel, confirm);
    surface.append(title, baseUrlField, tokenField, actions);
    dialog.appendChild(surface);
    const close = () => {
      document.removeEventListener('keydown', onKeyDown, true);
      dialog.remove();
    };
    const onKeyDown = (event) => {
      if (event.key === 'Escape') close();
    };
    cancel.addEventListener('click', close);
    confirm.addEventListener('click', close);
    dialog.addEventListener('click', (event) => {
      if (event.target === dialog) close();
    });
    document.addEventListener('keydown', onKeyDown, true);
    document.body.appendChild(dialog);
    requestAnimationFrame(() => baseUrlInput.focus());
  };
  const attach = () => {
    const header = findHeader();
    let bar = document.getElementById(topbarId);
    if (!isChatPage(header)) {
      bar?.remove();
      removePersonalDialog();
      return false;
    }
    const taskActionsButton = nativeTaskActionsButton(header);
    const taskActionsHost = taskActionsButton?.parentElement;
    if (!taskActionsHost) {
      bar?.remove();
      return false;
    }
    if (!bar) {
      bar = document.createElement('div');
      bar.id = topbarId;
      bar.setAttribute('role', 'group');
      bar.setAttribute('aria-label', 'FollowCodex 快捷工具');
      for (const [action, label, tooltip, path] of icons) {
        const item = document.createElement('button');
        item.type = 'button';
        item.className = 'follow-codex-skin-three-item';
        item.dataset.skinThreeAction = action;
        item.dataset.tooltip = tooltip;
        item.setAttribute('aria-label', tooltip);
        item.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true">' + path + '</svg>';
        item.addEventListener('click', () => {
          setSelected(bar, action);
          if (action === 'company') openPersonalDialog();
        });
        bar.appendChild(item);
      }
    }
    if (!bar.isConnected || bar.parentElement !== taskActionsHost) {
      taskActionsButton.after(bar);
    }
    const hostGap = parseFloat(getComputedStyle(taskActionsHost).columnGap) || 0;
    bar.style.marginLeft = Math.max(0, 30 - hostGap) + 'px';
    inheritNativeButtonStyle(bar, taskActionsButton);
    setSelected(bar, window[selectionKey] ?? null);
    return true;
  };
  attach();
  window[observerKey]?.disconnect?.();
  window[observerKey] = new MutationObserver(() => attach());
  window[observerKey].observe(document.body, { childList: true, subtree: true });
  return { applied: true, topbar: true };
})()
''';
  }
}

class CodexDreamSkinNativeRenderer {
  static const cssAssetPath = 'assets/dream_skins/dream-skin.css';
  static const rendererAssetPath = 'assets/dream_skins/renderer-inject.js';
  static const version = 'follow-codex-native-renderer-6';
  static const homeCompatibilityCss = r'''

/* FollowCodex compatibility for the current Codex home suggestion cards. */
html.codex-dream-skin .follow-codex-dream-home-suggestions {
  overflow: visible !important;
  box-sizing: border-box !important;
  width: calc(100% - (2 * var(--follow-codex-dream-home-content-inset, 0px))) !important;
  min-width: 0 !important;
  margin-inline: var(--follow-codex-dream-home-content-inset, 0px) !important;
}

html.codex-dream-skin .follow-codex-dream-home-card {
  box-sizing: border-box !important;
  display: flex !important;
  flex-direction: column !important;
  align-items: center !important;
  justify-content: space-between !important;
  gap: 14px !important;
  min-height: 118px !important;
  padding: 18px 16px 16px !important;
  text-align: center !important;
}

html.codex-dream-skin .follow-codex-dream-home-card .follow-codex-dream-home-icon-row {
  display: flex !important;
  flex: 0 0 auto !important;
  align-items: center !important;
  justify-content: center !important;
  width: 100% !important;
  min-width: 0 !important;
  margin: 0 !important;
  padding: 0 !important;
  line-height: 0 !important;
}

html.codex-dream-skin .follow-codex-dream-home-card .follow-codex-dream-home-icon-bubble {
  box-sizing: border-box !important;
  display: grid !important;
  place-items: center !important;
  position: relative !important;
  flex: 0 0 42px !important;
  width: 42px !important;
  height: 42px !important;
  min-width: 42px !important;
  min-height: 42px !important;
  align-self: center !important;
  justify-self: center !important;
  margin: 0 auto !important;
  padding: 0 !important;
  line-height: 0 !important;
  overflow: visible !important;
  border-radius: 50% !important;
}

html.codex-dream-skin .follow-codex-dream-home-card .follow-codex-dream-home-icon-bubble svg {
  display: block !important;
  position: absolute !important;
  left: 50% !important;
  top: 50% !important;
  flex: none !important;
  width: 21px !important;
  height: 21px !important;
  margin: 0 !important;
  padding: 0 !important;
  overflow: visible !important;
  transform-box: fill-box !important;
  transform-origin: center !important;
  transform:
    translate(
      calc(-50% + var(--follow-codex-dream-icon-shift-x, 0px)),
      calc(-50% + var(--follow-codex-dream-icon-shift-y, 0px))
    ) !important;
}

html.codex-dream-skin .follow-codex-dream-home-card .follow-codex-dream-home-icon-bubble svg * {
  transform-origin: center !important;
}

html.codex-dream-skin .follow-codex-dream-home-card .follow-codex-dream-home-label {
  display: flex !important;
  flex: 1 1 auto !important;
  align-items: flex-end !important;
  justify-content: center !important;
  width: 100% !important;
  min-width: 0 !important;
  text-align: center !important;
  line-height: 1.35 !important;
}

/* FollowCodex compatibility for current Codex home viewport sizing. The
   upstream preset assumes the home scope is the inner route surface; current
   Codex builds can otherwise let the home content exceed the viewport and show
   an unnecessary route scrollbar. */
html.codex-dream-skin main.main-surface.dream-skin-home-shell {
  height: 100vh !important;
  max-height: 100vh !important;
  min-height: 0 !important;
  overflow: hidden !important;
}

html.codex-dream-skin main.main-surface.dream-skin-home-shell .thread-scroll-container {
  height: 100% !important;
  min-height: 0 !important;
  overflow-y: hidden !important;
  scrollbar-gutter: auto !important;
}

html.codex-dream-skin .follow-codex-dream-home {
  /* The upstream preset narrows the whole home route with a fixed
     --thread-content-max-width. Inherit the native token instead, so the
     composer has exactly the same width it has with the default Codex skin. */
  --thread-content-max-width: inherit !important;
  height: 100% !important;
  min-height: 0 !important;
  overflow: hidden !important;
}

html.codex-dream-skin .follow-codex-dream-home-stage {
  box-sizing: border-box !important;
  flex: 1 1 auto !important;
  min-height: 0 !important;
  height: auto !important;
  padding: clamp(46px, 8vh, 82px) clamp(22px, 3.6vw, 46px) 210px !important;
  align-items: stretch !important;
  justify-content: flex-start !important;
  overflow: visible !important;
}

/* The composer is a native Codex control. Dream Skin may decorate its
   surface, but it must never take over its layout: keep Codex's own width,
   horizontal insets, and centering for every skin and every window size.
   In particular, do not raise its ancestor above the suggestion cards: a
   sticky ancestor has a larger transparent hit area that would intercept
   the native card buttons. */
/* Keep the whole native home composer frame (utility strip plus composer) at
   the requested viewport inset without changing its native width or height.
   Codex may replace the frame during a home-page render, so this must be a
   stable bottom anchor rather than a transform derived from a previous frame.
   Its inline geometry follows the four-card suggestion row on the home page. */
html.codex-dream-skin main.main-surface.dream-skin-home-shell
  .follow-codex-dream-home-composer-frame {
  position: fixed !important;
  inset-block-end: 20px !important;
  inset-inline-start: var(--follow-codex-dream-composer-inline-start, 0px) !important;
  width: var(--follow-codex-dream-composer-width, auto) !important;
  max-width: none !important;
  box-sizing: border-box !important;
}

/* Keep the native project selector available, but hide the extra label that
   upstream Dream Skin paints above it. Current Codex already renders this as
   a one-line utility strip above the composer; once the label is hidden, also
   remove the upstream title padding and the native oversized bottom padding so
   the strip keeps the same compact height as Codex's original composer cap. */
html.codex-dream-skin .follow-codex-dream-home .dream-skin-home-utility,
html.codex-dream-skin .follow-codex-dream-home div:has(> .horizontal-scroll-fade-mask [class*="project-selector"]) {
  box-sizing: border-box !important;
  min-height: 40px !important;
  height: 40px !important;
  padding: 5px 18px !important;
  margin-bottom: -1px !important;
  align-items: center !important;
}

html.codex-dream-skin .follow-codex-dream-home div.z-0.relative.\-mb-2 {
  display: flex !important;
  justify-content: center !important;
}

html.codex-dream-skin .follow-codex-dream-home div.z-0.relative.\-mb-2 > div {
  width: 95% !important;
}

html.codex-dream-skin .follow-codex-dream-home div:has(> .horizontal-scroll-fade-mask [class*="project-selector"])::before {
  content: none !important;
  display: none !important;
}

html.codex-dream-skin .follow-codex-dream-home .dream-skin-home-utility .horizontal-scroll-fade-mask {
  display: flex !important;
  min-height: 0 !important;
  height: 28px !important;
  align-items: center !important;
}

@media (max-height: 760px) {
  html.codex-dream-skin .follow-codex-dream-home > div:first-child {
    min-height: 0 !important;
    padding-top: 6px !important;
  }

  html.codex-dream-skin .follow-codex-dream-home-stage {
    padding-top: 36px !important;
    padding-bottom: 178px !important;
  }

  html.codex-dream-skin .follow-codex-dream-home > div:first-child > div:first-child {
    flex-basis: min(330px, calc(100vh - 255px)) !important;
    min-height: min(330px, calc(100vh - 255px)) !important;
  }

  html.codex-dream-skin .follow-codex-dream-home > div:first-child > div:first-child > div:first-child {
    height: clamp(210px, calc(100vh - 360px), 320px) !important;
    min-height: 210px !important;
  }

  html.codex-dream-skin .follow-codex-dream-home-card {
    min-height: 96px !important;
    padding-block: 12px !important;
  }

}

/* FollowCodex compatibility for current Codex light wide home composer
   visibility. The upstream wide-light surface is intentionally airy, but on
   pale portrait art it can visually disappear into the background. Keep the
   native composer interactive and readable without adding an extra bottom
   panel. */
html.codex-dream-skin[data-dream-shell="light"][data-dream-art-wide="true"]
  main.main-surface.dream-skin-home-shell .composer-surface-chrome {
  background: rgb(var(--ds-panel-rgb) / .90) !important;
  border: 1px solid rgb(var(--ds-muted-rgb) / .24) !important;
  box-shadow:
    inset 0 0 0 1px var(--ds-immersive-line),
    inset 0 1px rgb(var(--ds-panel-rgb) / .78) !important;
  backdrop-filter: blur(10px) saturate(104%) !important;
}
''';
  static const homeCompatibilityScript = r'''
;(() => {
  const STATE_KEY = "__CODEX_DREAM_SKIN_STATE__";
  const COMPAT_KEY = "__FOLLOW_CODEX_DREAM_SKIN_HOME_COMPAT__";
  const COMPAT_HOME_CLASS = "follow-codex-dream-home";
  const COMPAT_SUGGESTIONS_CLASS = "follow-codex-dream-home-suggestions";
  const COMPAT_CARD_CLASS = "follow-codex-dream-home-card";
  const COMPAT_ICON_ROW_CLASS = "follow-codex-dream-home-icon-row";
  const COMPAT_ICON_BUBBLE_CLASS = "follow-codex-dream-home-icon-bubble";
  const COMPAT_LABEL_CLASS = "follow-codex-dream-home-label";
  const COMPAT_STAGE_CLASS = "follow-codex-dream-home-stage";
  const COMPAT_COMPOSER_STACK_CLASS = "follow-codex-dream-home-composer-stack";
  const COMPAT_COMPOSER_FRAME_CLASS = "follow-codex-dream-home-composer-frame";
  const HOME_HEADING = "我们该构建什么";
  const SUGGESTION_LABELS = [
    "探索并理解代码",
    "构建新功能",
    "审查代码并提出修改建议",
    "修复问题和失败",
  ];
  const markedSelectors = [
    "[data-follow-codex-dream-home]",
    "[data-follow-codex-dream-home-suggestions]",
    "[data-follow-codex-dream-home-card]",
    "[data-follow-codex-dream-home-icon-row]",
    "[data-follow-codex-dream-home-icon-bubble]",
    "[data-follow-codex-dream-home-label]",
    "[data-follow-codex-dream-home-stage]",
    "[data-follow-codex-dream-home-composer-stack]",
    "[data-follow-codex-dream-home-composer-frame]",
  ];
  const textOf = (node) => (node?.textContent || "").replace(/\s+/g, " ").trim();
  const visible = (node) => {
    if (!node || typeof node.getBoundingClientRect !== "function") return false;
    const rect = node.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  };
  const commonAncestor = (nodes) => {
    const filtered = nodes.filter(Boolean);
    if (!filtered.length) return null;
    let candidate = filtered[0];
    while (candidate && !filtered.every((node) => candidate.contains(node))) {
      candidate = candidate.parentElement;
    }
    return candidate;
  };
  const directChildWithin = (ancestor, node) => {
    if (!ancestor || !node || !ancestor.contains(node) || ancestor === node) return null;
    let child = node;
    while (child?.parentElement && child.parentElement !== ancestor) {
      child = child.parentElement;
    }
    return child?.parentElement === ancestor ? child : null;
  };
  const realHomeScope = (shell, heading, suggestionsHost, buttons) => {
    const firstButton = buttons[0] || null;
    const nodes = [heading, suggestionsHost || firstButton].filter(Boolean);
    const candidates = Array.from(document.querySelectorAll("[role='main']"))
      .filter((candidate) => candidate !== shell && nodes.every((node) => candidate.contains(node)));
    if (candidates.length) return candidates[0];
    let common = commonAncestor(nodes);
    if (common && common !== shell) return common;
    const headingChild = directChildWithin(shell, heading);
    const suggestionsChild = directChildWithin(shell, suggestionsHost || firstButton);
    if (headingChild && headingChild === suggestionsChild) return headingChild;
    return null;
  };
  const clearCompatMarks = (keep = new Set()) => {
    // Only touch FollowCodex-owned classes. The native Codex
    // `group/home-suggestions` class and the upstream Dream Skin
    // `dream-skin-home*` classes are inputs for route detection; removing them
    // causes the page to bounce between home and non-home layouts.
    for (const node of document.querySelectorAll(markedSelectors.join(","))) {
      if (keep.has(node)) continue;
      node.classList.remove(
        COMPAT_HOME_CLASS,
        COMPAT_SUGGESTIONS_CLASS,
        COMPAT_CARD_CLASS,
        COMPAT_ICON_ROW_CLASS,
        COMPAT_ICON_BUBBLE_CLASS,
        COMPAT_LABEL_CLASS,
        COMPAT_STAGE_CLASS,
        COMPAT_COMPOSER_STACK_CLASS,
        COMPAT_COMPOSER_FRAME_CLASS,
      );
      node.removeAttribute("data-follow-codex-dream-home");
      node.removeAttribute("data-follow-codex-dream-home-suggestions");
      node.removeAttribute("data-follow-codex-dream-home-card");
      node.removeAttribute("data-follow-codex-dream-home-icon-row");
      node.removeAttribute("data-follow-codex-dream-home-icon-bubble");
      node.removeAttribute("data-follow-codex-dream-home-label");
      node.removeAttribute("data-follow-codex-dream-home-stage");
      node.removeAttribute("data-follow-codex-dream-home-composer-stack");
      node.removeAttribute("data-follow-codex-dream-home-composer-frame");
      node.style.removeProperty("--follow-codex-dream-composer-inline-start");
      node.style.removeProperty("--follow-codex-dream-composer-width");
      node.style.removeProperty("--follow-codex-dream-home-content-inset");
    }
    for (const node of document.querySelectorAll("[data-follow-codex-dream-home-shell]")) {
      if (keep.has(node)) continue;
      node.removeAttribute("data-follow-codex-dream-home-shell");
    }
  };
  const findSuggestionButtons = () => {
    const buttons = Array.from(document.querySelectorAll("button")).filter((button) => {
      const text = textOf(button);
      return visible(button) && SUGGESTION_LABELS.some((label) => text.includes(label));
    });
    return SUGGESTION_LABELS
      .map((label) => buttons.find((button) => textOf(button).includes(label)))
      .filter(Boolean);
  };
  const findHeadingInScope = (scope) => Array.from(
    (scope || document).querySelectorAll("h1,h2,h3,[data-feature='game-source'],div,span")
  ).filter((node) => {
    const text = textOf(node);
    return visible(node) && text.includes(HOME_HEADING) && text.length <= 80;
  }).sort((left, right) => {
    const textDelta = textOf(left).length - textOf(right).length;
    if (textDelta) return textDelta;
    const leftRect = left.getBoundingClientRect();
    const rightRect = right.getBoundingClientRect();
    return (leftRect.width * leftRect.height) - (rightRect.width * rightRect.height);
  })[0] || null;
  const findHomeContext = (shell, buttons) => {
    if (!shell || buttons.length < 4) return null;
    let scope = buttons[0];
    while (scope && scope !== shell.parentElement) {
      if (buttons.every((button) => scope.contains(button)) && textOf(scope).includes(HOME_HEADING)) {
        const heading = findHeadingInScope(scope);
        if (heading) return { scope, heading };
      }
      scope = scope.parentElement;
    }
    return null;
  };
  const cardCompatNodes = (button) => {
    const svg = button.querySelector("svg");
    const iconBubble = svg?.closest("span") || svg?.parentElement || null;
    const iconRow = iconBubble?.parentElement?.tagName === "SPAN"
      ? iconBubble.parentElement
      : iconBubble;
    const label = Array.from(button.querySelectorAll("span"))
      .reverse()
      .find((span) => !span.querySelector("svg") && textOf(span));
    return {
      button,
      iconBubble,
      iconRow,
      label,
      nodes: [button, iconRow, iconBubble, label].filter(Boolean),
    };
  };
  const composerFrameFor = (composer, home) => {
    let candidate = composer;
    while (candidate && candidate !== home) {
      const classes = candidate.classList;
      if (classes &&
          classes.contains("flex") &&
          classes.contains("w-full") &&
          classes.contains("flex-col") &&
          classes.contains("gap-2") &&
          classes.contains("relative")) {
        return candidate;
      }
      candidate = candidate.parentElement;
    }
    return null;
  };
  const anchorComposerFrame = (frame, geometrySource) => {
    if (!frame) return;
    const sourceRect = geometrySource?.getBoundingClientRect?.() || geometrySource;
    const rect = sourceRect?.width > 0 ? sourceRect : frame.getBoundingClientRect();
    const inlineStart = `${Math.round(rect.left * 100) / 100}px`;
    const width = `${Math.round(rect.width * 100) / 100}px`;
    if (frame.style.getPropertyValue("--follow-codex-dream-composer-inline-start") !== inlineStart) {
      frame.style.setProperty("--follow-codex-dream-composer-inline-start", inlineStart);
    }
    if (frame.style.getPropertyValue("--follow-codex-dream-composer-width") !== width) {
      frame.style.setProperty("--follow-codex-dream-composer-width", width);
    }
  };
  const alignHomeContentToHeading = (suggestionsHost, heading) => {
    if (!suggestionsHost || !heading) return null;
    const currentInset = Number.parseFloat(
      suggestionsHost.style.getPropertyValue("--follow-codex-dream-home-content-inset"),
    ) || 0;
    const suggestionsRect = suggestionsHost.getBoundingClientRect();
    const headingRect = heading.getBoundingClientRect();
    const baseLeft = suggestionsRect.left - currentInset;
    const baseWidth = suggestionsRect.width + (currentInset * 2);
    const nextInset = Math.max(0, Math.min(
      baseWidth / 2,
      headingRect.left - baseLeft,
    ));
    const value = `${Math.round(nextInset * 100) / 100}px`;
    if (suggestionsHost.style.getPropertyValue("--follow-codex-dream-home-content-inset") !== value) {
      suggestionsHost.style.setProperty("--follow-codex-dream-home-content-inset", value);
    }
    return {
      left: baseLeft + nextInset,
      width: Math.max(0, baseWidth - (nextInset * 2)),
    };
  };
  const centerSvgIcon = (svg) => {
    if (!svg || typeof svg.getBBox !== "function") return;
    try {
      const viewBox = svg.viewBox?.baseVal;
      const rect = svg.getBoundingClientRect();
      if (!viewBox || !viewBox.width || !viewBox.height || !rect.width || !rect.height) return;
      const box = svg.getBBox();
      if (!box.width || !box.height) return;
      const dx = ((viewBox.x + viewBox.width / 2) - (box.x + box.width / 2)) *
        (rect.width / viewBox.width);
      const dy = ((viewBox.y + viewBox.height / 2) - (box.y + box.height / 2)) *
        (rect.height / viewBox.height);
      const clamp = (value) => Math.max(-3, Math.min(3, value));
      svg.style.setProperty("--follow-codex-dream-icon-shift-x", `${clamp(dx).toFixed(2)}px`);
      svg.style.setProperty("--follow-codex-dream-icon-shift-y", `${clamp(dy).toFixed(2)}px`);
    } catch {
      svg.style.removeProperty("--follow-codex-dream-icon-shift-x");
      svg.style.removeProperty("--follow-codex-dream-icon-shift-y");
    }
  };
  const markCardInternals = (card) => {
    const { button, iconBubble, iconRow, label } = card;
    const svg = button.querySelector("svg");
    button.classList.add(COMPAT_CARD_CLASS);
    button.setAttribute("data-follow-codex-dream-home-card", "true");
    if (iconRow) {
      iconRow.classList.add(COMPAT_ICON_ROW_CLASS);
      iconRow.setAttribute("data-follow-codex-dream-home-icon-row", "true");
    }
    if (iconBubble) {
      iconBubble.classList.add(COMPAT_ICON_BUBBLE_CLASS);
      iconBubble.setAttribute("data-follow-codex-dream-home-icon-bubble", "true");
    }
    if (label) {
      label.classList.add(COMPAT_LABEL_CLASS);
      label.setAttribute("data-follow-codex-dream-home-label", "true");
    }
    centerSvgIcon(svg);
  };
  const ensure = () => {
    const shell = document.querySelector("main.main-surface") || document.querySelector("main");
    const hasNativeNewTaskFlow = Boolean(
      shell?.querySelector('[class*="home-suggestions"]'),
    );
    if (hasNativeNewTaskFlow) {
      clearCompatMarks();
      return false;
    }
    const buttons = findSuggestionButtons();
    const context = findHomeContext(shell, buttons);
    const heading = context?.heading || null;
    const hasHome = Boolean(shell && context && heading && buttons.length >= 4);
    if (!hasHome) {
      clearCompatMarks();
      return false;
    }
    const suggestionsHost = commonAncestor(buttons);
    const home = realHomeScope(shell, heading, suggestionsHost, buttons);
    if (!home) {
      clearCompatMarks();
      return false;
    }
    const stage = directChildWithin(home, suggestionsHost) || context.scope;
    const composer = document.querySelector(".composer-surface-chrome");
    let composerStack = composer;
    while (composerStack && composerStack !== home) {
      const style = getComputedStyle(composerStack);
      if (style.position === "sticky" || composerStack.classList.contains("sticky")) break;
      composerStack = composerStack.parentElement;
    }
    if (!composerStack || composerStack === home) composerStack = null;
    if (!composerStack && composer && stage?.contains(composer)) {
      composerStack = directChildWithin(stage, composer);
    }
    const composerFrame = composerFrameFor(composer, home);
    const chrome = document.getElementById("codex-dream-skin-chrome");
    const cardNodes = buttons.map((button) => cardCompatNodes(button));
    const keep = new Set([
      shell,
      chrome,
      home,
      stage,
      suggestionsHost,
      composerStack,
      composerFrame,
    ].filter(Boolean));
    for (const card of cardNodes) {
      for (const node of card.nodes) keep.add(node);
    }
    clearCompatMarks(keep);
    shell.setAttribute("data-follow-codex-dream-home-shell", "true");
    if (chrome) {
      chrome.setAttribute("data-follow-codex-dream-home-shell", "true");
    }
    home.classList.add(COMPAT_HOME_CLASS);
    home.setAttribute("data-follow-codex-dream-home", "true");
    if (stage) {
      stage.classList.add(COMPAT_STAGE_CLASS);
      stage.setAttribute("data-follow-codex-dream-home-stage", "true");
    }
    if (suggestionsHost) {
      suggestionsHost.classList.add(COMPAT_SUGGESTIONS_CLASS);
      suggestionsHost.setAttribute("data-follow-codex-dream-home-suggestions", "true");
    }
    const homeContentGeometry = alignHomeContentToHeading(suggestionsHost, heading);
    if (composerStack) {
      composerStack.classList.add(COMPAT_COMPOSER_STACK_CLASS);
      composerStack.setAttribute("data-follow-codex-dream-home-composer-stack", "true");
    }
    if (composerFrame) {
      composerFrame.classList.add(COMPAT_COMPOSER_FRAME_CLASS);
      composerFrame.setAttribute("data-follow-codex-dream-home-composer-frame", "true");
      anchorComposerFrame(composerFrame, homeContentGeometry || suggestionsHost);
    }
    for (const card of cardNodes) markCardInternals(card);
    return true;
  };
  window[COMPAT_KEY]?.cleanup?.();
  window[STATE_KEY]?.ensure?.({ root: false, route: true, layout: true });
  let frame = 0;
  const scheduleEnsure = () => {
    if (frame) return;
    frame = requestAnimationFrame(() => {
      frame = 0;
      ensure();
    });
  };
  const observer = new MutationObserver(() => scheduleEnsure());
  window.addEventListener("resize", scheduleEnsure);
  const cleanup = () => {
    if (frame) {
      cancelAnimationFrame(frame);
      frame = 0;
    }
    observer.disconnect();
    window.removeEventListener("resize", scheduleEnsure);
    clearCompatMarks();
    if (window[COMPAT_KEY]?.cleanup === cleanup) delete window[COMPAT_KEY];
  };
  window[COMPAT_KEY] = { cleanup, ensure, scheduleEnsure };
  const state = window[STATE_KEY];
  if (state && !state.followCodexHomeCompatibilityWrapped) {
    const upstreamCleanup = state.cleanup;
    state.cleanup = (...args) => {
      cleanup();
      return upstreamCleanup?.apply(state, args);
    };
    state.followCodexHomeCompatibilityWrapped = true;
  }
  ensure();
  observer.observe(document.documentElement, { childList: true, subtree: true });
})();
''';

  static String buildPayload({
    required String css,
    required String renderer,
    required String artDataUri,
    required Map<String, dynamic> theme,
    String cssExtension = '',
  }) {
    final resolvedCss = '$css\n$homeCompatibilityCss\n$cssExtension';
    final themeId = theme['id']?.toString().trim();
    // The renderer only replaces its <style> contents when this revision
    // changes. Include the bundled CSS as well as the package extension, so
    // reapplying the same package refreshes a newer FollowCodex renderer.
    final styleRevision =
        'follow-codex-dream-${themeId?.isNotEmpty == true ? themeId : 'custom'}-${css.hashCode}-${cssExtension.hashCode}';
    final upstreamPayload = renderer
        .replaceAll('__DREAM_SKIN_CSS_JSON__', jsonEncode(resolvedCss))
        .replaceAll('__DREAM_SKIN_ART_JSON__', jsonEncode(artDataUri))
        .replaceAll('__DREAM_SKIN_THEME_JSON__', jsonEncode(theme))
        .replaceAll('__DREAM_SKIN_VERSION_JSON__', jsonEncode(version))
        .replaceAll(
            '__DREAM_SKIN_STYLE_REVISION_JSON__', jsonEncode(styleRevision));
    return '$upstreamPayload\n$homeCompatibilityScript';
  }
}

class CodexChatSkinController {
  CodexChatSkinController({
    Iterable<int>? ports,
    this.timeout = const Duration(milliseconds: 700),
    HttpClient Function()? httpClientFactory,
    Future<WebSocket> Function(Uri uri)? webSocketConnector,
  })  : ports = List<int>.unmodifiable(ports ?? const <int>[9222]),
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _webSocketConnector =
            webSocketConnector ?? ((uri) => WebSocket.connect(uri.toString()));

  final List<int> ports;
  final Duration timeout;
  final HttpClient Function() _httpClientFactory;
  final Future<WebSocket> Function(Uri uri) _webSocketConnector;

  Future<void> apply(ChatSkin skin) async {
    if (skin.isDreamSkin) {
      await _evaluate(CodexChatSkinScripts.restore());
      await _evaluate(await _buildNativeDreamSkinPayload(skin));
      return;
    }
    final assetPath = skin.dreamAssetPath;
    String? dataUri;
    if (assetPath != null) {
      final asset = await rootBundle.load(assetPath);
      final bytes = asset.buffer.asUint8List(
        asset.offsetInBytes,
        asset.lengthInBytes,
      );
      dataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    }
    await _evaluate(
      CodexChatSkinScripts.apply(skin, dreamBackgroundDataUri: dataUri),
    );
  }

  Future<void> applyTheme(CodexThemeMode themeMode) =>
      _evaluate(CodexChatSkinScripts.applyTheme(themeMode));

  Future<void> applyExternalCss(String css) =>
      _evaluate(CodexChatSkinScripts.applyExternalCss(css));

  Future<void> applyExternalDreamSkin({
    required List<int> backgroundBytes,
    required Map<String, dynamic> theme,
    String cssExtension = '',
  }) async {
    final css =
        await rootBundle.loadString(CodexDreamSkinNativeRenderer.cssAssetPath);
    final renderer = await rootBundle
        .loadString(CodexDreamSkinNativeRenderer.rendererAssetPath);
    await _evaluate(CodexDreamSkinNativeRenderer.buildPayload(
      css: css,
      renderer: renderer,
      artDataUri: 'data:image/jpeg;base64,${base64Encode(backgroundBytes)}',
      theme: theme,
      cssExtension: cssExtension,
    ));
  }

  Future<String> _buildNativeDreamSkinPayload(ChatSkin skin) async {
    final imagePath = skin.dreamAssetPath;
    final themePath = skin.dreamThemeAssetPath;
    if (imagePath == null || themePath == null) {
      throw ArgumentError.value(skin, 'skin', 'Expected a Dream Skin');
    }
    final image = await rootBundle.load(imagePath);
    final themeText = await rootBundle.loadString(themePath);
    final css =
        await rootBundle.loadString(CodexDreamSkinNativeRenderer.cssAssetPath);
    final renderer = await rootBundle
        .loadString(CodexDreamSkinNativeRenderer.rendererAssetPath);
    final decodedTheme = jsonDecode(themeText);
    if (decodedTheme is! Map) {
      throw const FormatException('Dream Skin 主题配置无效');
    }
    final bytes = image.buffer.asUint8List(
      image.offsetInBytes,
      image.lengthInBytes,
    );
    return CodexDreamSkinNativeRenderer.buildPayload(
      css: css,
      renderer: renderer,
      artDataUri: 'data:image/jpeg;base64,${base64Encode(bytes)}',
      theme: Map<String, dynamic>.from(decodedTheme),
    );
  }

  Future<void> restore() => _evaluate(CodexChatSkinScripts.restore());

  Future<void> waitForEndpoint({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final deadline = DateTime.now().add(timeout);
    CodexChatSkinException? lastError;
    while (DateTime.now().isBefore(deadline)) {
      try {
        await _findTarget();
        return;
      } on CodexChatSkinException catch (error) {
        if (!error.endpointUnavailable) {
          rethrow;
        }
        lastError = error;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw lastError ??
        const CodexChatSkinException(
          'Codex CDP 端点未在预期时间内启动',
          endpointUnavailable: true,
        );
  }

  Future<void> _evaluate(String expression) async {
    final target = await _findTarget();
    final socket =
        await _webSocketConnector(target.webSocketUri).timeout(timeout);
    try {
      socket.add(jsonEncode(<String, Object>{
        'id': 1,
        'method': 'Runtime.evaluate',
        'params': <String, Object>{
          'expression': expression,
          'returnByValue': true,
          'awaitPromise': false,
        },
      }));
      await for (final message in socket.timeout(timeout)) {
        final decoded = jsonDecode(message as String);
        if (decoded is! Map || decoded['id'] != 1) {
          continue;
        }
        final error = decoded['error'];
        if (error != null) {
          throw CodexChatSkinException('CDP 执行失败：$error');
        }
        final exceptionDetails =
            (decoded['result'] as Map?)?['exceptionDetails'];
        if (exceptionDetails != null) {
          throw const CodexChatSkinException('Codex 拒绝了皮肤样式注入');
        }
        return;
      }
      throw const CodexChatSkinException('CDP 未返回皮肤注入结果');
    } on CodexChatSkinException {
      rethrow;
    } on TimeoutException {
      throw const CodexChatSkinException(
        'CDP 连接超时',
        endpointUnavailable: true,
      );
    } on SocketException {
      throw const CodexChatSkinException(
        '未找到可用的 Codex CDP 端点',
        endpointUnavailable: true,
      );
    } catch (_) {
      throw const CodexChatSkinException(
        '无法连接到 Codex CDP 端点',
        endpointUnavailable: true,
      );
    } finally {
      await socket.close();
    }
  }

  Future<_CdpTarget> _findTarget() async {
    for (final port in ports) {
      final client = _httpClientFactory();
      try {
        final request = await client
            .getUrl(Uri.parse('http://127.0.0.1:$port/json/list'))
            .timeout(timeout);
        final response = await request.close().timeout(timeout);
        if (response.statusCode != HttpStatus.ok) {
          continue;
        }
        final payload = await utf8.decoder.bind(response).join();
        final targets = jsonDecode(payload);
        if (targets is! List) {
          continue;
        }
        final pages = targets
            .whereType<Map>()
            .map(_CdpTarget.tryParse)
            .whereType<_CdpTarget>()
            .where((target) => target.isPage)
            .toList();
        final codexTargets =
            pages.where((candidate) => candidate.isCodex).toList();
        final target = codexTargets.isNotEmpty
            ? codexTargets.first
            : (pages.length == 1 ? pages.single : null);
        if (target != null) {
          return target;
        }
      } on TimeoutException {
        // Try the next configured local port.
      } on SocketException {
        // Try the next configured local port.
      } on HttpException {
        // Try the next configured local port.
      } on FormatException {
        // A non-CDP service must never be treated as a browser target.
      } finally {
        client.close(force: true);
      }
    }
    throw const CodexChatSkinException(
      '未找到可用的 Codex CDP 端点',
      endpointUnavailable: true,
    );
  }
}

class _CdpTarget {
  const _CdpTarget({
    required this.type,
    required this.title,
    required this.url,
    required this.webSocketUri,
  });

  static _CdpTarget? tryParse(Map<dynamic, dynamic> json) {
    final webSocketDebuggerUrl = json['webSocketDebuggerUrl'] as String?;
    if (webSocketDebuggerUrl == null || webSocketDebuggerUrl.isEmpty) {
      return null;
    }
    try {
      return _CdpTarget(
        type: json['type'] as String? ?? '',
        title: json['title'] as String? ?? '',
        url: json['url'] as String? ?? '',
        webSocketUri: Uri.parse(webSocketDebuggerUrl),
      );
    } on FormatException {
      return null;
    }
  }

  final String type;
  final String title;
  final String url;
  final Uri webSocketUri;

  bool get isPage => type == 'page';

  bool get isCodex {
    final haystack = '$title $url'.toLowerCase();
    return haystack.contains('codex') || haystack.contains('chatgpt');
  }
}
