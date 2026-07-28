import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/toolbar_state.dart';

void main() {
  test('profile selection switches between personal and company', () {
    const state = ToolbarState();

    final company = state.selectProfile(ActiveProfile.company);
    final personal = company.selectProfile(ActiveProfile.personal);

    expect(company.activeSelection, ActiveSelection.company);
    expect(personal.activeSelection, ActiveSelection.personal);
  });

  test('hosts toggle is independent from selected profile', () {
    const state = ToolbarState(activeSelection: ActiveSelection.company);

    final toggled = state.toggleHosts();

    expect(toggled.activeSelection, ActiveSelection.company);
    expect(toggled.hostsEnabled, isTrue);
  });

  test('provider auto sync toggle is independent from selected profile', () {
    const state = ToolbarState(activeSelection: ActiveSelection.company);

    final toggled = state.toggleProviderAutoSync();

    expect(toggled.activeSelection, ActiveSelection.company);
    expect(toggled.hostsEnabled, isFalse);
    expect(toggled.providerAutoSyncEnabled, isTrue);
  });

  test('hosts changes preserve provider auto sync state', () {
    const state = ToolbarState(
      activeSelection: ActiveSelection.company,
      providerAutoSyncEnabled: true,
    );

    final updated = state.copyWith(hostsEnabled: true);

    expect(updated.activeSelection, ActiveSelection.company);
    expect(updated.hostsEnabled, isTrue);
    expect(updated.providerAutoSyncEnabled, isTrue);
  });

  test('profile and model selection share one single selected value', () {
    const state = ToolbarState(
      activeSelection: ActiveSelection.company,
      hostsEnabled: true,
    );

    final selected = state.selectModel(ActiveModel.qwen);
    final personal = selected.selectProfile(ActiveProfile.personal);

    expect(selected.hostsEnabled, isTrue);
    expect(selected.activeSelection, ActiveSelection.qwen);
    expect(personal.hostsEnabled, isTrue);
    expect(personal.activeSelection, ActiveSelection.personal);
  });
}
