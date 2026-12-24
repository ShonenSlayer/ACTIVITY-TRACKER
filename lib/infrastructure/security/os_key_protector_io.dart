import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

/// Thrown when OS-protected key wrapping or unwrapping fails.
final class OsKeyProtectionException implements Exception {
  const OsKeyProtectionException(this.message);

  final String message;

  @override
  String toString() => 'OsKeyProtectionException: $message';
}

/// Platform interface for OS-backed key protection (DPAPI on Windows).
abstract interface class OsKeyProtector {
  bool get isSupported;
  String get providerName;

  Uint8List protect(Uint8List plainBytes);
  Uint8List unprotect(Uint8List protectedBlob);
}

OsKeyProtector createOsKeyProtector() {
  if (Platform.isWindows) {
    return _WindowsDpapiKeyProtector();
  }
  return const _UnsupportedNativeKeyProtector();
}

final class _UnsupportedNativeKeyProtector implements OsKeyProtector {
  const _UnsupportedNativeKeyProtector();

  @override
  bool get isSupported => false;

  @override
  String get providerName => 'unsupported_${Platform.operatingSystem}';

  @override
  Uint8List protect(Uint8List plainBytes) => throw OsKeyProtectionException(
    'OS key protection is not implemented on ${Platform.operatingSystem}; '
    'use passphrase-protected database encryption.',
  );

  @override
  Uint8List unprotect(Uint8List protectedBlob) =>
      throw OsKeyProtectionException(
        'OS key protection is not implemented on ${Platform.operatingSystem}; '
        'use passphrase-protected database encryption.',
      );
}

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;
  external Pointer<Uint8> pbData;
}

typedef _CryptProtectDataNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Void> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptProtectDataDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Void> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

typedef _GetProcessHeapNative = Pointer<Void> Function();
typedef _GetProcessHeapDart = Pointer<Void> Function();

typedef _HeapAllocNative = Pointer<Void> Function(
  Pointer<Void> hHeap,
  Uint32 dwFlags,
  IntPtr dwBytes,
);
typedef _HeapAllocDart = Pointer<Void> Function(
  Pointer<Void> hHeap,
  int dwFlags,
  int dwBytes,
);

typedef _HeapFreeNative = Int32 Function(
  Pointer<Void> hHeap,
  Uint32 dwFlags,
  Pointer<Void> lpMem,
);
typedef _HeapFreeDart = int Function(
  Pointer<Void> hHeap,
  int dwFlags,
  Pointer<Void> lpMem,
);

typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> hMem);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> hMem);

/// Windows DPAPI (`CryptProtectData` / `CryptUnprotectData`) protector bound
/// to the signed-in Windows user account without requiring Flutter C++ plugins.
final class _WindowsDpapiKeyProtector implements OsKeyProtector {
  static const int _cryptProtectUiForbidden = 0x1;
  static const int _heapZeroMemory = 0x8;
  static final Uint8List _appEntropy = Uint8List.fromList(
    utf8.encode('activity-learning-tracker:sqlite3mc-dek-v1'),
  );

  DynamicLibrary? _crypt32;
  DynamicLibrary? _kernel32;
  Pointer<Void>? _processHeap;

  void _ensureLoaded() {
    if (_crypt32 != null) return;
    _crypt32 = DynamicLibrary.open('crypt32.dll');
    _kernel32 = DynamicLibrary.open('kernel32.dll');
    final getHeap = _kernel32!
        .lookupFunction<_GetProcessHeapNative, _GetProcessHeapDart>(
          'GetProcessHeap',
        );
    _processHeap = getHeap();
  }

  @override
  bool get isSupported {
    if (!Platform.isWindows) return false;
    try {
      _ensureLoaded();
      return _processHeap != null && _processHeap != nullptr;
    } catch (_) {
      return false;
    }
  }

  @override
  String get providerName => 'windows_dpapi';

  @override
  Uint8List protect(Uint8List plainBytes) {
    if (plainBytes.isEmpty) {
      throw const OsKeyProtectionException(
        'Cannot protect empty key material.',
      );
    }
    return _invokeDpapi(inputBytes: plainBytes, protectMode: true);
  }

  @override
  Uint8List unprotect(Uint8List protectedBlob) {
    if (protectedBlob.isEmpty) {
      throw const OsKeyProtectionException(
        'Protected database key blob is empty or missing.',
      );
    }
    return _invokeDpapi(inputBytes: protectedBlob, protectMode: false);
  }

  Uint8List _invokeDpapi({
    required Uint8List inputBytes,
    required bool protectMode,
  }) {
    _ensureLoaded();
    final heap = _processHeap!;
    final heapAlloc = _kernel32!
        .lookupFunction<_HeapAllocNative, _HeapAllocDart>('HeapAlloc');
    final heapFree = _kernel32!.lookupFunction<_HeapFreeNative, _HeapFreeDart>(
      'HeapFree',
    );
    final localFree = _kernel32!
        .lookupFunction<_LocalFreeNative, _LocalFreeDart>('LocalFree');

    final inBuf = heapAlloc(
      heap,
      _heapZeroMemory,
      inputBytes.length,
    ).cast<Uint8>();
    final entBuf = heapAlloc(
      heap,
      _heapZeroMemory,
      _appEntropy.length,
    ).cast<Uint8>();
    final inBlob = heapAlloc(
      heap,
      _heapZeroMemory,
      sizeOf<_DataBlob>(),
    ).cast<_DataBlob>();
    final entBlob = heapAlloc(
      heap,
      _heapZeroMemory,
      sizeOf<_DataBlob>(),
    ).cast<_DataBlob>();
    final outBlob = heapAlloc(
      heap,
      _heapZeroMemory,
      sizeOf<_DataBlob>(),
    ).cast<_DataBlob>();

    if (inBuf == nullptr ||
        entBuf == nullptr ||
        inBlob == nullptr ||
        entBlob == nullptr ||
        outBlob == nullptr) {
      if (inBuf != nullptr) heapFree(heap, 0, inBuf.cast());
      if (entBuf != nullptr) heapFree(heap, 0, entBuf.cast());
      if (inBlob != nullptr) heapFree(heap, 0, inBlob.cast());
      if (entBlob != nullptr) heapFree(heap, 0, entBlob.cast());
      if (outBlob != nullptr) heapFree(heap, 0, outBlob.cast());
      throw const OsKeyProtectionException(
        'Failed to allocate unmanaged memory for Windows DPAPI.',
      );
    }

    try {
      inBuf.asTypedList(inputBytes.length).setAll(0, inputBytes);
      entBuf.asTypedList(_appEntropy.length).setAll(0, _appEntropy);

      inBlob.ref
        ..cbData = inputBytes.length
        ..pbData = inBuf;
      entBlob.ref
        ..cbData = _appEntropy.length
        ..pbData = entBuf;

      final fn = _crypt32!
          .lookupFunction<_CryptProtectDataNative, _CryptProtectDataDart>(
            protectMode ? 'CryptProtectData' : 'CryptUnprotectData',
          );

      final ok = fn(
        inBlob,
        nullptr,
        entBlob,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        outBlob,
      );
      if (ok == 0 || outBlob.ref.pbData == nullptr || outBlob.ref.cbData <= 0) {
        throw OsKeyProtectionException(
          protectMode
              ? 'Windows DPAPI failed to protect database key.'
              : 'Windows DPAPI failed to unlock protected database key.',
        );
      }

      try {
        final copy = Uint8List.fromList(
          outBlob.ref.pbData.asTypedList(outBlob.ref.cbData),
        );
        return copy;
      } finally {
        outBlob.ref.pbData
            .asTypedList(outBlob.ref.cbData)
            .fillRange(0, outBlob.ref.cbData, 0);
        localFree(outBlob.ref.pbData.cast());
      }
    } finally {
      inBuf.asTypedList(inputBytes.length).fillRange(0, inputBytes.length, 0);
      entBuf
          .asTypedList(_appEntropy.length)
          .fillRange(0, _appEntropy.length, 0);
      heapFree(heap, 0, inBuf.cast());
      heapFree(heap, 0, entBuf.cast());
      heapFree(heap, 0, inBlob.cast());
      heapFree(heap, 0, entBlob.cast());
      heapFree(heap, 0, outBlob.cast());
    }
  }
}
