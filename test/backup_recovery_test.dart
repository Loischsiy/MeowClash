import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meowclash/common/archive.dart';
import 'package:path/path.dart' as p;

void main() {
  group('backup size limits', () {
    Uint8List backup() => ZipEncoder().encodeBytes(Archive()
      ..addJson('config.json', {'value': 'abc' * 1000})
      ..addFile(ArchiveFile.noCompress('profiles/p.yaml', 2, [1, 2])));

    void changeFirstSize(Uint8List zip, int size) {
      final directory = ZipDirectory()..read(InputMemoryStream(zip));
      ByteData.sublistView(zip).setUint32(
        directory.centralDirectoryOffset + 24,
        size,
        Endian.little,
      );
    }

    test('reads compressed and stored files', () {
      final archive = decodeBackup(backup());
      expect(archive.find('config.json')!.content.length, greaterThan(3000));
      expect(archive.find('profiles/p.yaml')!.content, [1, 2]);
    });

    test('rejects the aggregate size before inflating any entry', () {
      final zip = backup();
      changeFirstSize(zip, maxBackupBytes);
      expect(
          () => decodeBackup(zip),
          throwsA(isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('512 MiB'),
          )));
    });

    test('stops decompression when an entry understates its size', () {
      final zip = backup();
      changeFirstSize(zip, 1);
      expect(() => decodeBackup(zip), throwsFormatException);
    });
  });

  group('backup recovery path checks', () {
    final home = p.join('tmp', 'meowclash');
    final profiles = p.join(home, 'profiles');

    test('allows files restored under profiles', () {
      expect(
        isSafeBackupProfileEntry(
          homeDirPath: home,
          profilesPath: profiles,
          entryName: p.join('profiles', 'profile.yaml'),
        ),
        isTrue,
      );
    });

    test('rejects traversal and non-profile writes', () {
      for (final entryName in [
        p.join('profiles', '..', 'evil.yaml'),
        p.join('..', 'evil.yaml'),
        p.join('cores', 'MeowClashCore'),
      ]) {
        expect(
          isSafeBackupProfileEntry(
            homeDirPath: home,
            profilesPath: profiles,
            entryName: entryName,
          ),
          isFalse,
        );
      }
    });

    test('rejects absolute paths', () {
      expect(
        isSafeBackupProfileEntry(
          homeDirPath: home,
          profilesPath: profiles,
          entryName: p.absolute('evil.yaml'),
        ),
        isFalse,
      );
    });
  });
}
