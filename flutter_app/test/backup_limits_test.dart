import 'package:mekanzeka_app/features/settings/presentation/backup_screen.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rejects oversize bytes', () {
    expect(
      () => validateBackupEnvelope(byteLength: maxBackupBytes + 1),
      throwsFormatException,
    );
  });

  test('rejects too many entries', () {
    expect(
      () => validateBackupEnvelope(
        byteLength: 100,
        entryCount: maxArchiveEntries + 1,
      ),
      throwsFormatException,
    );
  });

  test('accepts modest archive', () {
    expect(
      () => validateBackupEnvelope(byteLength: 1024, entryCount: 3),
      returnsNormally,
    );
  });

  test('rejects an entry above the per-entry limit', () {
    expect(
      () => validateBackupEnvelope(
        byteLength: 100,
        entryCount: 1,
        entrySizes: [maxBackupEntryBytes + 1],
      ),
      throwsFormatException,
    );
  });

  test('rejects total uncompressed size above the limit (zip bomb)', () {
    const n = maxBackupUncompressedBytes ~/ maxBackupEntryBytes + 1;
    expect(
      () => validateBackupEnvelope(
        byteLength: 100,
        entryCount: n,
        entrySizes: List.filled(n, maxBackupEntryBytes),
      ),
      throwsFormatException,
    );
  });

  test('declared sizes of a real zip are read and accepted', () {
    final archive = Archive()
      ..addFile(ArchiveFile('manifest.json', 2, [123, 125]))
      ..addFile(ArchiveFile('a.wasm', 4, [0, 97, 115, 109]));
    final decoded = ZipDecoder().decodeBytes(ZipEncoder().encode(archive)!);
    expect(decoded.files.map((f) => f.size), [2, 4]);
    expect(
      () => validateBackupEnvelope(
        byteLength: 100,
        entryCount: decoded.length,
        entrySizes: decoded.files.map((f) => f.size),
      ),
      returnsNormally,
    );
  });
}
