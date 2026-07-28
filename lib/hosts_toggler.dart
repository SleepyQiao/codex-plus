import 'dart:io';

class HostsToggleResult {
  const HostsToggleResult({
    required this.enabled,
    required this.verified,
    required this.message,
  });

  final bool enabled;
  final bool verified;
  final String message;
}

class HostsToggler {
  HostsToggler({String hostsPath = defaultHostsPath}) : _hostsPath = hostsPath;

  static const beginMarker = '# FollowCodex hosts toggle begin';
  static const endMarker = '# FollowCodex hosts toggle end';
  static const entryLine = '127.0.0.1 chatgpt.com chat.openai.com ab.chatgpt.com';
  static const defaultHostsPath = r'C:\Windows\System32\drivers\etc\hosts';
  static const targetAddress = '127.0.0.1';
  static const targetHosts = ['chatgpt.com', 'chat.openai.com', 'ab.chatgpt.com'];

  final String _hostsPath;

  Future<bool> readEnabled() async {
    final file = File(_hostsPath);
    final content = await file.exists() ? await file.readAsString() : '';
    return isEnabled(content);
  }

  Future<HostsToggleResult> toggle() async {
    final file = File(_hostsPath);
    final content = await file.exists() ? await file.readAsString() : '';
    final currentlyEnabled = isEnabled(content);
    final nextEnabled = !currentlyEnabled;
    final updated =
        currentlyEnabled ? removeContent(content) : addContent(content);

    await file.writeAsString(updated);
    await _flushDns();

    final readBack = await file.exists() ? await file.readAsString() : '';
    final verified = nextEnabled ? isEnabled(readBack) : !isEnabled(readBack);

    return HostsToggleResult(
      enabled: nextEnabled,
      verified: verified,
      message: verified
          ? (nextEnabled ? 'Hosts entry added.' : 'Hosts entry removed.')
          : 'Hosts was written but verification failed.',
    );
  }

  bool isEnabled(String content) {
    return _containsManagedBlock(content) || _containsAnyTargetHost(content);
  }

  String addContent(String content) {
    var normalized = _trimTrailingBlankLines(_removeTargets(content));
    if (normalized.isNotEmpty &&
        !normalized.endsWith('\r\n') &&
        !normalized.endsWith('\n')) {
      normalized += '\r\n';
    }

    return '$normalized$entryLine\r\n';
  }

  String removeContent(String content) {
    return _removeTargets(content);
  }

  Future<void> _flushDns() async {
    try {
      await Process.run('ipconfig.exe', ['/flushdns']);
    } catch (_) {}
  }

  bool _containsManagedBlock(String content) {
    return content.contains(beginMarker) &&
        content.contains(entryLine) &&
        content.contains(endMarker);
  }

  bool _containsAnyTargetHost(String content) {
    for (final line in content.split(RegExp(r'\r?\n'))) {
      final activePart = line.split('#').first;
      final tokens = activePart.split(RegExp(r'\s+')).where((token) {
        return token.trim().isNotEmpty;
      });
      if (tokens.any(targetHosts.contains)) {
        return true;
      }
    }
    return false;
  }

  String _removeTargets(String content) {
    final withoutManagedBlocks = _removeManagedBlocks(content);
    final hadTrailingNewline = withoutManagedBlocks.endsWith('\n') ||
        withoutManagedBlocks.endsWith('\r');
    final lines = withoutManagedBlocks.split(RegExp(r'\r?\n'));
    final updatedLines = <String>[];

    for (final line in lines) {
      if (line.isEmpty) {
        updatedLines.add(line);
        continue;
      }

      final commentStart = line.indexOf('#');
      final activePart =
          commentStart >= 0 ? line.substring(0, commentStart) : line;
      final commentPart = commentStart >= 0 ? line.substring(commentStart) : '';
      final tokens = activePart.split(RegExp(r'\s+')).where((token) {
        return token.trim().isNotEmpty;
      }).toList();

      if (tokens.isEmpty) {
        updatedLines.add(line);
        continue;
      }

      final address = tokens.first;
      final remainingHosts =
          tokens.skip(1).where((host) => !targetHosts.contains(host)).toList();
      final removedAny = remainingHosts.length != tokens.length - 1;

      if (!removedAny) {
        updatedLines.add(line);
        continue;
      }

      if (remainingHosts.isEmpty) {
        if (commentPart.trim().isNotEmpty) {
          updatedLines.add(commentPart);
        }
        continue;
      }

      final rebuilt = '$address ${remainingHosts.join(' ')}';
      updatedLines.add(commentPart.isEmpty ? rebuilt : '$rebuilt $commentPart');
    }

    final cleaned = updatedLines.join('\r\n');
    return hadTrailingNewline && cleaned.isNotEmpty ? '$cleaned\r\n' : cleaned;
  }

  String _removeManagedBlocks(String content) {
    var updated = content;
    while (true) {
      final begin = updated.indexOf(beginMarker);
      if (begin < 0) {
        return updated;
      }

      final markerEnd = updated.indexOf(endMarker, begin);
      if (markerEnd < 0) {
        return updated;
      }

      var end = markerEnd + endMarker.length;
      if (end + 2 <= updated.length &&
          updated.substring(end, end + 2) == '\r\n') {
        end += 2;
      } else if (end + 1 <= updated.length &&
          updated.substring(end, end + 1) == '\n') {
        end += 1;
      }

      updated = updated.replaceRange(begin, end, '');
    }
  }

  String _trimTrailingBlankLines(String content) {
    var updated = content;
    while (updated.endsWith('\r\n\r\n')) {
      updated = updated.substring(0, updated.length - 2);
    }
    while (updated.endsWith('\n\n')) {
      updated = updated.substring(0, updated.length - 1);
    }
    return updated;
  }
}
