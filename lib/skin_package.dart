import 'dart:convert';
import 'dart:io';

import 'codex_chat_skin.dart';
import 'codex_theme.dart';

enum ChatSkinPackageKind { palette, dream }

class ChatSkinPackage {
  const ChatSkinPackage({
    required this.id,
    required this.name,
    required this.description,
    required this.kind,
    required this.order,
    required this.swatchColor,
    required this.directory,
    this.backgroundPath,
    this.themePath,
    this.stylePath,
  });

  final String id;
  final String name;
  final String description;
  final ChatSkinPackageKind kind;
  final int order;
  final String swatchColor;
  final Directory directory;
  final String? backgroundPath;
  final String? themePath;
  final String? stylePath;

  Future<bool> hasDeclaredFiles() async {
    for (final path in [backgroundPath, themePath, stylePath]) {
      if (path != null && !await File(path).exists()) return false;
    }
    return true;
  }

  Future<CodexThemeMode?> preferredCodexTheme() async {
    if (kind != ChatSkinPackageKind.dream || themePath == null) {
      return null;
    }
    final decoded = jsonDecode(await File(themePath!).readAsString());
    if (decoded is! Map) return null;
    return CodexThemeReader.parseAppearanceValue(decoded['appearance']);
  }

  static ChatSkinPackage fromManifest({
    required Directory directory,
    required Map<String, Object?> manifest,
  }) {
    final id = _requiredString(manifest, 'id');
    if (id !=
            directory.uri.pathSegments.where((part) => part.isNotEmpty).last ||
        !RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$').hasMatch(id)) {
      throw const FormatException('皮肤目录名必须与合法的 id 一致');
    }
    final schemaVersion = manifest['schemaVersion'];
    if (schemaVersion != 1) {
      throw const FormatException('仅支持 schemaVersion: 1');
    }
    final kind = switch (_requiredString(manifest, 'kind')) {
      'palette' => ChatSkinPackageKind.palette,
      'dream' => ChatSkinPackageKind.dream,
      _ => throw const FormatException('不支持的皮肤 kind'),
    };
    final background = _safeOptionalPath(directory, manifest['background']);
    final theme = _safeOptionalPath(directory, manifest['theme']);
    final style = _safeOptionalPath(directory, manifest['style']);
    if (kind == ChatSkinPackageKind.dream) {
      if (background == null || theme == null) {
        throw const FormatException('Dream 皮肤需要 background 和 theme');
      }
    }
    if (kind == ChatSkinPackageKind.palette && style == null) {
      throw const FormatException('Palette 皮肤需要 style');
    }
    return ChatSkinPackage(
      id: id,
      name: _requiredString(manifest, 'name'),
      description: (manifest['description'] as String?)?.trim() ?? '',
      kind: kind,
      order: manifest['order'] is int ? manifest['order'] as int : 0,
      swatchColor: _color(manifest['swatchColor']),
      directory: directory,
      backgroundPath: background,
      themePath: theme,
      stylePath: style,
    );
  }

  static String _requiredString(Map<String, Object?> manifest, String key) {
    final value = (manifest[key] as String?)?.trim();
    if (value == null || value.isEmpty) {
      throw FormatException('缺少 $key');
    }
    return value;
  }

  static String _color(Object? value) {
    final color = (value as String?)?.trim() ?? '';
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) {
      throw const FormatException('swatchColor 必须是 #RRGGBB');
    }
    return color;
  }

  static String? _safeOptionalPath(Directory directory, Object? value) {
    if (value == null) return null;
    final relative = (value as String?)?.trim();
    if (relative == null || relative.isEmpty) return null;
    final normalized = relative.replaceAll('\\', '/');
    if (normalized.startsWith('/') ||
        normalized.split('/').any((part) => part == '..' || part.isEmpty)) {
      throw const FormatException('皮肤文件路径必须位于皮肤目录内');
    }
    return '${directory.path}${Platform.pathSeparator}${normalized.replaceAll('/', Platform.pathSeparator)}';
  }
}

class ChatSkinPackageCatalog {
  ChatSkinPackageCatalog({
    String? rootPath,
    Map<String, String>? environment,
    this.seedBuiltIns = false,
  }) : root = Directory(
            rootPath ?? _defaultRoot(environment ?? Platform.environment));

  final Directory root;

  /// Retained for API compatibility. Built-in packages are never seeded.
  final bool seedBuiltIns;

  Future<List<ChatSkinPackage>> load() async {
    if (!await root.exists()) return const [];
    final packages = <ChatSkinPackage>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      try {
        final manifestFile =
            File('${entity.path}${Platform.pathSeparator}skin.json');
        if (!await manifestFile.exists()) continue;
        final decoded = jsonDecode(await manifestFile.readAsString());
        if (decoded is! Map) continue;
        final package = ChatSkinPackage.fromManifest(
          directory: entity,
          manifest: Map<String, Object?>.from(decoded),
        );
        if (await package.hasDeclaredFiles()) packages.add(package);
      } catch (_) {
        // One invalid third-party package must never hide valid skin packages.
      }
    }
    packages.sort((a, b) {
      final byOrder = a.order.compareTo(b.order);
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });
    return packages;
  }

  static String _defaultRoot(Map<String, String> environment) {
    final home = environment['HOME'];
    if (home != null && home.trim().isNotEmpty) {
      return '${home.trim()}/Library/Application Support/FollowCodex/skins';
    }
    return '${Directory.systemTemp.path}${Platform.pathSeparator}FollowCodex${Platform.pathSeparator}skins';
  }
}

class ChatSkinSelectionStore {
  ChatSkinSelectionStore({String? path, Map<String, String>? environment})
      : path = path ?? _defaultPath(environment ?? Platform.environment);

  final String path;

  Future<String?> read() async {
    final value =
        await File(path).exists() ? await File(path).readAsString() : '';
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : legacyPackageIdReplacement(trimmed);
  }

  Future<void> write(String skinId) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      '${legacyPackageIdReplacement(skinId)}\n',
      flush: true,
    );
  }

  Future<void> clear() async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  static String _defaultPath(Map<String, String> environment) {
    final root = ChatSkinPackageCatalog._defaultRoot(environment);
    return '${Directory(root).parent.path}${Platform.pathSeparator}selected-skin.txt';
  }

  static String legacyPackageIdReplacement(String id) {
    return switch (id.trim()) {
      'skin-1' => 'zhao-xin',
      'skin-2' => 'lanting-ink-yasuo',
      final value => value,
    };
  }
}

extension ChatSkinPackageApplication on CodexChatSkinController {
  Future<void> applyPackage(ChatSkinPackage package) async {
    switch (package.kind) {
      case ChatSkinPackageKind.palette:
        await applyExternalCss(await File(package.stylePath!).readAsString());
      case ChatSkinPackageKind.dream:
        final theme = jsonDecode(await File(package.themePath!).readAsString());
        if (theme is! Map) throw const FormatException('皮肤主题配置无效');
        final css = package.stylePath == null
            ? ''
            : await File(package.stylePath!).readAsString();
        await applyExternalDreamSkin(
          backgroundBytes: await File(package.backgroundPath!).readAsBytes(),
          theme: Map<String, dynamic>.from(theme),
          cssExtension: css,
        );
    }
  }
}

extension FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
