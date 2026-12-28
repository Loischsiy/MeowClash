import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart';

const maxBackupBytes = 512 * 1024 * 1024;

Archive decodeBackup(List<int> data) {
  final directory = ZipDirectory()..read(InputMemoryStream(data));
  var remaining = maxBackupBytes;
  for (final header in directory.fileHeaders) {
    if (header.uncompressedSize < 0 || header.uncompressedSize > remaining) {
      throw const FormatException('Unpacked backup exceeds the 512 MiB limit');
    }
    remaining -= header.uncompressedSize;
  }

  final archive = Archive();
  for (final header in directory.fileHeaders) {
    final file = header.file!;
    final name = file.filename;
    final unixType = header.externalFileAttributes >> 28;
    if (name.endsWith('/') ||
        name.endsWith(r'\') ||
        (header.versionMadeBy >> 8 == 3 && unixType != 0 && unixType != 8)) {
      continue;
    }
    final output = _BackupOutput(header.uncompressedSize);
    if (file.compressionMethod == CompressionType.deflate) {
      // archive 4.0.7 buffers all inflated bytes before writing to its sink.
      ZLibCodec(raw: true).decoder.startChunkedConversion(output)
        ..add(file.getStream(decompress: false).toUint8List())
        ..close();
    } else {
      file.decompress(output);
    }
    if (output.length != header.uncompressedSize) {
      throw const FormatException('Invalid backup entry size');
    }
    archive.addFile(ArchiveFile.bytes(name, output.getBytes()));
  }
  return archive;
}

// A forged ZIP size must not allow an entry to expand beyond its allocation.
class _BackupOutput extends OutputMemoryStream implements Sink<List<int>> {
  _BackupOutput(this.limit) : super(size: limit);

  final int limit;

  void _check(int count) {
    if (count > limit - length) {
      throw const FormatException('Backup entry exceeds its declared size');
    }
  }

  @override
  void add(List<int> data) => writeBytes(data);

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }
}

bool isSafeBackupProfileEntry({
  required String homeDirPath,
  required String profilesPath,
  required String entryName,
}) {
  if (isAbsolute(entryName) ||
      split(entryName).any((segment) => segment == "..")) {
    return false;
  }
  final filePath = join(homeDirPath, entryName);
  return isWithin(homeDirPath, filePath) && isWithin(profilesPath, filePath);
}

extension ArchiveExt on Archive {
  void addDirectoryToArchive(String dirPath, String parentPath) {
    final dir = Directory(dirPath);
    final entities = dir.listSync(recursive: false);
    for (final entity in entities) {
      final relativePath = relative(entity.path, from: parentPath);
      if (entity is File) {
        final data = entity.readAsBytesSync();
        final archiveFile = ArchiveFile.bytes(relativePath, data);
        addFile(archiveFile);
      } else if (entity is Directory) {
        addDirectoryToArchive(entity.path, parentPath);
      }
    }
  }

  void addJson<T>(String name, T raw) {
    final jsonString = json.encode(raw);
    final data = utf8.encode(jsonString);
    addFile(
      ArchiveFile.bytes(name, data),
    );
  }
}
