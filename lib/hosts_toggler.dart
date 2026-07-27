import 'dart:io';

typedef HostsProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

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
  HostsToggler({
    String? hostsPath,
    HostsProcessRunner? runProcess,
    bool? useMacElevatedWrite,
  })  : _hostsPath = hostsPath ?? defaultHostsPath,
        _runProcess = runProcess ?? Process.run,
        _useMacElevatedWrite = useMacElevatedWrite ??
            (Platform.isMacOS && (hostsPath ?? defaultHostsPath) == '/etc/hosts');

  static const beginMarker = '# FollowCodex hosts toggle begin';
  static const endMarker = '# FollowCodex hosts toggle end';
  static const entryLine =
      '127.0.0.1 chatgpt.com chat.openai.com ab.chatgpt.com api.openai.com openai.com';
  static String get defaultHostsPath => Platform.isWindows
      ? r'C:\Windows\System32\drivers\etc\hosts'
      : '/etc/hosts';
  static const targetAddress = '127.0.0.1';
  static const targetHosts = [
    'chatgpt.com',
    'chat.openai.com',
    'ab.chatgpt.com',
    'api.openai.com',
    'openai.com',
  ];

  final String _hostsPath;
  final HostsProcessRunner _runProcess;
  final bool _useMacElevatedWrite;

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

    await _writeHostsContent(updated);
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
    if (Platform.isWindows) {
      try {
        await _runProcess('ipconfig.exe', ['/flushdns']);
      } catch (_) {}
      return;
    }
    if (Platform.isMacOS) {
      try {
        await _runProcess('dscacheutil', ['-flushcache']);
        await _runProcess('killall', ['-HUP', 'mDNSResponder']);
      } catch (_) {}
    }
  }

  Future<void> _writeHostsContent(String content) async {
    if (!_useMacElevatedWrite) {
      await File(_hostsPath).writeAsString(content);
      return;
    }
    await _writeMacSystemHosts(content);
  }

  Future<void> _writeMacSystemHosts(String content) async {
    final tempFile = File(
      '${Directory.systemTemp.path}/follow_codex_hosts_${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await tempFile.writeAsString(content);
    try {
      final command = [
        '/usr/bin/install -o root -g wheel -m 644 '
            '${_shellQuote(tempFile.path)} ${_shellQuote(_hostsPath)}',
        '(/usr/bin/dscacheutil -flushcache >/dev/null 2>&1 || true)',
        '(/usr/bin/killall -HUP mDNSResponder >/dev/null 2>&1 || true)',
      ].join(' && ');
      final result = await _runProcess(
        'osascript',
        [
          '-e',
          'do shell script ${_appleScriptString(command)} with administrator privileges',
        ],
      );
      if (result.exitCode != 0) {
        throw ProcessException(
          'osascript',
          const ['-e', 'do shell script ... with administrator privileges'],
          [result.stdout, result.stderr]
              .where((part) => part.toString().trim().isNotEmpty)
              .join('\n'),
          result.exitCode,
        );
      }
    } finally {
      try {
        await tempFile.delete();
      } catch (_) {}
    }
  }

  String _shellQuote(String value) {
    return "'${value.replaceAll("'", "'\"'\"'")}'";
  }

  String _appleScriptString(String value) {
    return '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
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
