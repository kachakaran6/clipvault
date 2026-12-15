import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/ads/ad_gate.dart';
import '../../../core/crypto/vault_crypto_service.dart';
import '../../../core/media_source/media_source_sheet.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/share/share_intent_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';

class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  static const _pinHashKey = 'vault_pin_hash';
  static const _pinSaltKey = 'vault_pin_salt';
  static const _encKeyKey = 'vault_enc_key';
  static const _lockoutUntilKey = 'vault_lockout_until';
  static const _failedAttemptsKey = 'vault_failed_attempts';

  bool _loading = true;
  bool _hasPin = false;
  bool _unlocked = false;
  bool _confirmedWarning = false;
  String _pinInput = '';
  String? _error;
  DateTime? _lockoutUntil;
  List<File> _vaultFiles = [];
  Uint8List? _encKey;

  @override
  void initState() {
    super.initState();
    _initVault();
  }

  Future<void> _initVault() async {
    final storage = ref.read(secureStorageProvider);
    final hash = await storage.read(key: _pinHashKey);
    final lockStr = await storage.read(key: _lockoutUntilKey);
    DateTime? lockUntil;
    if (lockStr != null) {
      final ms = int.tryParse(lockStr);
      if (ms != null) lockUntil = DateTime.fromMillisecondsSinceEpoch(ms);
    }
    if (!mounted) return;
    setState(() {
      _hasPin = hash != null && hash.isNotEmpty;
      _lockoutUntil = lockUntil;
      _loading = false;
    });
  }

  Future<Directory> _vaultDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, '.clipvault_private'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<void> _loadVaultFiles() async {
    final dir = await _vaultDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.cvault'))
        .toList();
    if (mounted) setState(() => _vaultFiles = files);
  }

  Future<Uint8List> _getOrCreateKey() async {
    if (_encKey != null) return _encKey!;
    final storage = ref.read(secureStorageProvider);
    final existing = await storage.read(key: _encKeyKey);
    if (existing != null) {
      _encKey = base64Url.decode(existing);
      return _encKey!;
    }
    final rng = Random.secure();
    final bytes = Uint8List.fromList(List<int>.generate(32, (_) => rng.nextInt(256)));
    await storage.write(key: _encKeyKey, value: base64UrlEncode(bytes));
    _encKey = bytes;
    return bytes;
  }

  Future<void> _submitPin() async {
    if (_pinInput.length < 4) {
      setState(() => _error = 'Enter at least 4 digits.');
      return;
    }
    if (_lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!)) {
      final secs = _lockoutUntil!.difference(DateTime.now()).inSeconds;
      setState(() => _error = 'Vault locked. Try again in ${secs}s.');
      return;
    }

    final storage = ref.read(secureStorageProvider);
    if (!_hasPin) {
      if (!_confirmedWarning) {
        setState(() => _error = 'Please confirm the PIN recovery warning.');
        return;
      }
      final salt = VaultCryptoService.generateSalt();
      final hash = VaultCryptoService.hashPin(_pinInput, salt);
      await storage.write(key: _pinSaltKey, value: salt);
      await storage.write(key: _pinHashKey, value: hash);
      await _getOrCreateKey();
      await _loadVaultFiles();
      AnalyticsService.captureEvent('vault_unlocked', {'setup': true});
      if (mounted) {
        setState(() {
          _hasPin = true;
          _unlocked = true;
          _pinInput = '';
          _error = null;
        });
      }
      return;
    }

    final salt = await storage.read(key: _pinSaltKey) ?? '';
    final hash = await storage.read(key: _pinHashKey) ?? '';
    if (VaultCryptoService.verifyPin(_pinInput, salt, hash)) {
      await storage.delete(key: _failedAttemptsKey);
      await storage.delete(key: _lockoutUntilKey);
      await _getOrCreateKey();
      await _loadVaultFiles();
      AnalyticsService.captureEvent('vault_unlocked', {'setup': false});
      if (mounted) {
        setState(() {
          _unlocked = true;
          _pinInput = '';
          _error = null;
        });
      }
    } else {
      final prev =
          int.tryParse(await storage.read(key: _failedAttemptsKey) ?? '0') ?? 0;
      final next = prev + 1;
      await storage.write(key: _failedAttemptsKey, value: '$next');
      if (next >= VaultCryptoService.maxFailedAttempts) {
        final until = DateTime.now().add(VaultCryptoService.lockoutDuration);
        await storage.write(
          key: _lockoutUntilKey,
          value: '${until.millisecondsSinceEpoch}',
        );
        _lockoutUntil = until;
      }
      if (mounted) {
        setState(() {
          _pinInput = '';
          _error = next >= VaultCryptoService.maxFailedAttempts
              ? 'Too many attempts. Locked for 5 minutes.'
              : 'Incorrect PIN ($next/${VaultCryptoService.maxFailedAttempts}).';
        });
      }
    }
  }

  Future<void> _openDecrypted(File vaultFile, {bool share = false}) async {
    final key = await _getOrCreateKey();
    final cipher = await vaultFile.readAsBytes();
    final plain = VaultCryptoService.decryptBytes(cipher, key);
    final tmpDir = await getTemporaryDirectory();
    final name = p.basenameWithoutExtension(vaultFile.path);
    final tmpFile = File(p.join(tmpDir.path, name));
    await tmpFile.writeAsBytes(plain, flush: true);
    if (share) {
      await ShareIntentService.shareFile(tmpFile.path);
    } else {
      await OpenFilex.open(tmpFile.path);
    }
  }

  Future<void> _importToVault() async {
    final item = await MediaSourceSheet.pickFile(
      context,
      ref,
      title: 'Import to Private Vault',
      filter: MediaToolFilter.any,
      toolName: 'vault',
    );
    if (item == null || !mounted) return;
    final src = File(item.filePath);
    if (!src.existsSync()) return;
    final key = await _getOrCreateKey();
    final plain = await src.readAsBytes();
    final cipher = VaultCryptoService.encryptBytes(plain, key);
    final dir = await _vaultDir();
    final outName = '${p.basename(item.filePath)}.cvault';
    await File(p.join(dir.path, outName)).writeAsBytes(cipher, flush: true);
    await _loadVaultFiles();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Encrypted and added to Vault.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_unlocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Private Vault')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_rounded, size: 56, color: colors.primary),
                const SizedBox(height: 14),
                Text(
                  _hasPin ? 'Enter Vault PIN' : 'Set a 4–6 Digit PIN',
                  style: AppTypography.title(context),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 6; i++)
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _pinInput.length
                              ? colors.primary
                              : colors.surfaceAlt,
                          border: Border.all(color: colors.outline),
                        ),
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: AppTypography.caption(context)
                        .copyWith(color: colors.error),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (!_hasPin) ...[
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: _confirmedWarning,
                    onChanged: (v) =>
                        setState(() => _confirmedWarning = v ?? false),
                    title: Text(
                      'I understand that if I forget my PIN, vault files cannot be recovered.',
                      style: AppTypography.caption(context),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'C', '0', 'OK'])
                      SizedBox(
                        width: 72,
                        height: 52,
                        child: OutlinedButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            if (d == 'C') {
                              setState(() => _pinInput = '');
                            } else if (d == 'OK') {
                              _submitPin();
                            } else if (_pinInput.length < 6) {
                              setState(() => _pinInput += d);
                            }
                          },
                          child: Text(d),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Private Vault'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Import from phone',
            onPressed: _importToVault,
          ),
          IconButton(
            icon: const Icon(Icons.lock_outline_rounded),
            tooltip: 'Lock Vault',
            onPressed: () => setState(() => _unlocked = false),
          ),
        ],
      ),
      body: SafeArea(
        child: _vaultFiles.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_rounded, size: 56, color: colors.primary),
                    const SizedBox(height: 12),
                    Text('Vault is empty', style: AppTypography.title(context)),
                    const SizedBox(height: 4),
                    Text(
                      'Move private files from Library or import from phone.',
                      style: AppTypography.caption(context)
                          .copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _importToVault,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Import from phone'),
                    ),
                  ],
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _vaultFiles.length,
                itemBuilder: (ctx, i) {
                  final f = _vaultFiles[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: AppRadii.r14,
                      border: Border.all(color: colors.outline),
                    ),
                    child: ListTile(
                      leading: Icon(Icons.lock_rounded, color: colors.primary),
                      title: Text(
                        p.basenameWithoutExtension(f.path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'open') await _openDecrypted(f);
                          if (v == 'share') await _openDecrypted(f, share: true);
                          if (v == 'delete') {
                            await f.delete();
                            await _loadVaultFiles();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'open', child: Text('Open')),
                          PopupMenuItem(value: 'share', child: Text('Share')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
