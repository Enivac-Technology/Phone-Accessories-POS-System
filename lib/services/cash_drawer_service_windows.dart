import 'dart:ffi';
import 'dart:io';

import 'package:printing/printing.dart';

final class _DocInfo1W extends Struct {
  external Pointer<Uint16> pDocName;
  external Pointer<Uint16> pOutputFile;
  external Pointer<Uint16> pDatatype;
}

typedef _LocalAllocNative = Pointer<Void> Function(Uint32 uFlags, IntPtr uBytes);
typedef _LocalAllocDart = Pointer<Void> Function(int uFlags, int uBytes);

typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> hMem);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> hMem);

typedef _OpenPrinterWNative = Int32 Function(
  Pointer<Uint16> pPrinterName,
  Pointer<IntPtr> phPrinter,
  Pointer<Void> pDefault,
);
typedef _OpenPrinterWDart = int Function(
  Pointer<Uint16> pPrinterName,
  Pointer<IntPtr> phPrinter,
  Pointer<Void> pDefault,
);

typedef _StartDocPrinterWNative = Uint32 Function(
  IntPtr hPrinter,
  Uint32 level,
  Pointer<_DocInfo1W> pDocInfo,
);
typedef _StartDocPrinterWDart = int Function(
  int hPrinter,
  int level,
  Pointer<_DocInfo1W> pDocInfo,
);

typedef _StartPagePrinterNative = Int32 Function(IntPtr hPrinter);
typedef _StartPagePrinterDart = int Function(int hPrinter);

typedef _WritePrinterNative = Int32 Function(
  IntPtr hPrinter,
  Pointer<Uint8> pBuf,
  Uint32 cbBuf,
  Pointer<Uint32> pcWritten,
);
typedef _WritePrinterDart = int Function(
  int hPrinter,
  Pointer<Uint8> pBuf,
  int cbBuf,
  Pointer<Uint32> pcWritten,
);

typedef _EndPagePrinterNative = Int32 Function(IntPtr hPrinter);
typedef _EndPagePrinterDart = int Function(int hPrinter);

typedef _EndDocPrinterNative = Int32 Function(IntPtr hPrinter);
typedef _EndDocPrinterDart = int Function(int hPrinter);

typedef _ClosePrinterNative = Int32 Function(IntPtr hPrinter);
typedef _ClosePrinterDart = int Function(int hPrinter);

class CashDrawerService {
  static const int _lptr = 0x0040; // LMEM_FIXED | LMEM_ZEROINIT

  /// Standard ESC/POS cash drawer kick pulse for both Pin 2 and Pin 5.
  static const List<int> _kickBytes = [
    0x1B, 0x70, 0x00, 0x19, 0xFA, // ESC p 0 25 250 (Pin 2)
    0x1B, 0x70, 0x01, 0x19, 0xFA, // ESC p 1 25 250 (Pin 5)
  ];

  static Future<String?> _resolvePosPrinterName(String? preferred) async {
    if (preferred != null && preferred.trim().isNotEmpty) {
      return preferred.trim();
    }
    try {
      final printers = await Printing.listPrinters();
      if (printers.isEmpty) return null;
      for (final p in printers) {
        final upper = p.name.toUpperCase();
        if (upper.contains('POS') && !upper.contains('MHT')) {
          return p.name;
        }
      }
      final def = printers.where((p) => p.isDefault);
      return def.isNotEmpty ? def.first.name : printers.first.name;
    } catch (_) {
      return null;
    }
  }

  /// Sends a raw ESC/POS cash-drawer kick command directly to the POS receipt
  /// printer via the Windows print spooler (`winspool.drv`).
  static Future<bool> openDrawer({String? printerName}) async {
    if (!Platform.isWindows) return false;

    final target = await _resolvePosPrinterName(printerName);
    if (target == null || target.isEmpty) return false;

    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final winspool = DynamicLibrary.open('winspool.drv');

    final localAlloc =
        kernel32.lookupFunction<_LocalAllocNative, _LocalAllocDart>('LocalAlloc');
    final localFree =
        kernel32.lookupFunction<_LocalFreeNative, _LocalFreeDart>('LocalFree');

    final openPrinter =
        winspool.lookupFunction<_OpenPrinterWNative, _OpenPrinterWDart>('OpenPrinterW');
    final startDocPrinter = winspool
        .lookupFunction<_StartDocPrinterWNative, _StartDocPrinterWDart>('StartDocPrinterW');
    final startPagePrinter = winspool
        .lookupFunction<_StartPagePrinterNative, _StartPagePrinterDart>('StartPagePrinter');
    final writePrinter =
        winspool.lookupFunction<_WritePrinterNative, _WritePrinterDart>('WritePrinter');
    final endPagePrinter =
        winspool.lookupFunction<_EndPagePrinterNative, _EndPagePrinterDart>('EndPagePrinter');
    final endDocPrinter =
        winspool.lookupFunction<_EndDocPrinterNative, _EndDocPrinterDart>('EndDocPrinter');
    final closePrinter =
        winspool.lookupFunction<_ClosePrinterNative, _ClosePrinterDart>('ClosePrinter');

    Pointer<Uint16> allocUtf16(String text) {
      final units = text.codeUnits;
      final ptr = localAlloc(_lptr, (units.length + 1) * 2).cast<Uint16>();
      final list = ptr.asTypedList(units.length + 1);
      for (var i = 0; i < units.length; i++) {
        list[i] = units[i];
      }
      list[units.length] = 0;
      return ptr;
    }

    final pName = allocUtf16(target);
    final pDocName = allocUtf16('Cash Drawer Kick');
    final pDatatype = allocUtf16('RAW');
    final phPrinter = localAlloc(_lptr, sizeOf<IntPtr>()).cast<IntPtr>();
    final pDocInfo = localAlloc(_lptr, sizeOf<_DocInfo1W>()).cast<_DocInfo1W>();
    final pData = localAlloc(_lptr, _kickBytes.length).cast<Uint8>();
    final pWritten = localAlloc(_lptr, sizeOf<Uint32>()).cast<Uint32>();

    int hPrinter = 0;
    try {
      if (openPrinter(pName, phPrinter, nullptr) == 0) {
        return false;
      }
      hPrinter = phPrinter.value;

      pDocInfo.ref.pDocName = pDocName;
      pDocInfo.ref.pOutputFile = nullptr;
      pDocInfo.ref.pDatatype = pDatatype;

      if (startDocPrinter(hPrinter, 1, pDocInfo) == 0) {
        return false;
      }
      try {
        if (startPagePrinter(hPrinter) == 0) {
          return false;
        }
        try {
          final buf = pData.asTypedList(_kickBytes.length);
          for (var i = 0; i < _kickBytes.length; i++) {
            buf[i] = _kickBytes[i];
          }
          final ok =
              writePrinter(hPrinter, pData, _kickBytes.length, pWritten) != 0;
          return ok && pWritten.value == _kickBytes.length;
        } finally {
          endPagePrinter(hPrinter);
        }
      } finally {
        endDocPrinter(hPrinter);
      }
    } catch (_) {
      return false;
    } finally {
      if (hPrinter != 0) {
        closePrinter(hPrinter);
      }
      localFree(pName.cast());
      localFree(pDocName.cast());
      localFree(pDatatype.cast());
      localFree(phPrinter.cast());
      localFree(pDocInfo.cast());
      localFree(pData.cast());
      localFree(pWritten.cast());
    }
  }
}
