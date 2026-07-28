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

class ToolbarState {
  const ToolbarState({
    this.activeSelection = ActiveSelection.personal,
    this.hostsEnabled = false,
    this.providerAutoSyncEnabled = false,
  });

  final ActiveSelection activeSelection;
  final bool hostsEnabled;
  final bool providerAutoSyncEnabled;

  ToolbarState copyWith({
    ActiveSelection? activeSelection,
    bool? hostsEnabled,
    bool? providerAutoSyncEnabled,
  }) {
    return ToolbarState(
      activeSelection: activeSelection ?? this.activeSelection,
      hostsEnabled: hostsEnabled ?? this.hostsEnabled,
      providerAutoSyncEnabled:
          providerAutoSyncEnabled ?? this.providerAutoSyncEnabled,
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
}
