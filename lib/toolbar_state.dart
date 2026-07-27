import 'dart:io';

import 'codex_chat_skin.dart';

enum ActiveProfile {
  personal,
  company,
}

enum ActiveModel {
  deepSeek,
  glm,
  qwen,
}

enum ActiveSelection {
  personal,
  company,
  deepSeek,
  glm,
  qwen,
}

extension ActiveSelectionStorage on ActiveSelection {
  String get storageValue => switch (this) {
        ActiveSelection.personal => 'personal',
        ActiveSelection.company => 'company',
        ActiveSelection.deepSeek => 'deepseek',
        ActiveSelection.glm => 'glm',
        ActiveSelection.qwen => 'qwen',
      };

  static ActiveSelection? parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'personal' => ActiveSelection.personal,
      'company' => ActiveSelection.company,
      'deepseek' || 'deep_seek' || 'deep-seek' => ActiveSelection.deepSeek,
      'glm' => ActiveSelection.glm,
      'qwen' => ActiveSelection.qwen,
      _ => null,
    };
  }
}

class ToolbarSelectionStore {
  ToolbarSelectionStore({
    String? path,
    Map<String, String>? environment,
  }) : path = path ?? _defaultPath(environment ?? Platform.environment);

  final String path;

  Future<ActiveSelection?> read() async {
    final file = File(path);
    if (!await file.exists()) {
      return null;
    }
    return ActiveSelectionStorage.parse(await file.readAsString());
  }

  Future<void> write(ActiveSelection selection) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(selection.storageValue, flush: true);
  }

  static String _defaultPath(Map<String, String> environment) {
    final appData = environment['APPDATA'];
    if (appData != null && appData.trim().isNotEmpty) {
      return _joinPath(
        _joinPath(appData.trim(), 'FollowCodex'),
        'toolbar-selection.txt',
      );
    }
    final userProfile = environment['USERPROFILE'];
    if (userProfile != null && userProfile.trim().isNotEmpty) {
      return _joinPath(
        _joinPath(userProfile.trim(), '.follow_codex'),
        'toolbar-selection.txt',
      );
    }
    return _joinPath(
      _joinPath(Directory.systemTemp.path, 'FollowCodex'),
      'toolbar-selection.txt',
    );
  }

  static String _joinPath(String parent, String child) {
    final normalized = parent.endsWith(r'\') || parent.endsWith('/')
        ? parent.substring(0, parent.length - 1)
        : parent;
    final separator =
        normalized.contains(r'\') || RegExp(r'^[A-Za-z]:').hasMatch(normalized)
            ? r'\'
            : Platform.pathSeparator;
    return '$normalized$separator$child';
  }
}

class ToolbarState {
  const ToolbarState({
    this.activeSelection = ActiveSelection.personal,
    this.hostsEnabled = false,
    this.providerAutoSyncEnabled = false,
    this.chatSkin = ChatSkin.skin1,
    this.chatSkinId = 'zhao-xin',
    this.chatSkinApplied = false,
  });

  final ActiveSelection activeSelection;
  final bool hostsEnabled;
  final bool providerAutoSyncEnabled;
  final ChatSkin chatSkin;
  final String chatSkinId;
  final bool chatSkinApplied;

  ToolbarState copyWith({
    ActiveSelection? activeSelection,
    bool? hostsEnabled,
    bool? providerAutoSyncEnabled,
    ChatSkin? chatSkin,
    String? chatSkinId,
    bool? chatSkinApplied,
  }) {
    return ToolbarState(
      activeSelection: activeSelection ?? this.activeSelection,
      hostsEnabled: hostsEnabled ?? this.hostsEnabled,
      providerAutoSyncEnabled:
          providerAutoSyncEnabled ?? this.providerAutoSyncEnabled,
      chatSkin: chatSkin ?? this.chatSkin,
      chatSkinId: chatSkinId ?? this.chatSkinId,
      chatSkinApplied: chatSkinApplied ?? this.chatSkinApplied,
    );
  }

  ToolbarState selectProfile(ActiveProfile profile) {
    return copyWith(
      activeSelection: profile == ActiveProfile.company
          ? ActiveSelection.company
          : ActiveSelection.personal,
    );
  }

  ToolbarState selectModel(ActiveModel model) {
    return copyWith(
      activeSelection: switch (model) {
        ActiveModel.deepSeek => ActiveSelection.deepSeek,
        ActiveModel.glm => ActiveSelection.glm,
        ActiveModel.qwen => ActiveSelection.qwen,
      },
    );
  }

  ToolbarState toggleHosts() {
    return copyWith(
      hostsEnabled: !hostsEnabled,
    );
  }

  ToolbarState toggleProviderAutoSync() {
    return copyWith(
      providerAutoSyncEnabled: !providerAutoSyncEnabled,
    );
  }

  ToolbarState selectChatSkin(ChatSkin skin) {
    return copyWith(chatSkin: skin, chatSkinId: skin.packageId);
  }

  ToolbarState selectChatSkinId(String id, {ChatSkin? legacySkin}) {
    return copyWith(chatSkinId: id, chatSkin: legacySkin);
  }

  ToolbarState setChatSkinApplied(bool applied) {
    return copyWith(chatSkinApplied: applied);
  }
}
