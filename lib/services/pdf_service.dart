import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/recipe.dart';
import 'image_storage.dart';

/// 레시피를 PDF 로 만들어 기기에 저장하거나 다른 앱으로 공유한다.
class PdfService {
  PdfService._();

  static pw.ThemeData? _theme;

  /// 한글 표시를 위해 앱에 포함된 Noto Sans KR 을 쓴다 (오프라인 동작).
  static Future<pw.ThemeData> _loadTheme() async {
    return _theme ??= pw.ThemeData.withFont(
      base: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf')),
      bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansKR-Bold.ttf')),
    );
  }

  static Future<Uint8List> build(Recipe recipe, {String? categoryName}) async {
    final theme = await _loadTheme();
    final accent = PdfColor.fromHex('#E8642C');
    // 대표 사진과 본문 이미지를 미리 읽어 둔다 (없는 사진은 건너뜀)
    final images = <String, pw.MemoryImage>{};
    for (final name in recipe.photos) {
      final bytes = await ImageStorage.read(name);
      if (bytes != null && bytes.isNotEmpty) images[name] = pw.MemoryImage(bytes);
    }
    final cover = images[recipe.coverPhoto];

    final doc = pw.Document(title: recipe.title, author: '나만의 레시피', theme: theme);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ),
        build: (ctx) => [
          if (categoryName != null)
            pw.Text(categoryName, style: pw.TextStyle(color: accent, fontSize: 11)),
          pw.SizedBox(height: 4),
          pw.Text(recipe.title, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(
            DateFormat('yyyy.MM.dd').format(recipe.updatedAt),
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
          pw.Divider(color: accent, thickness: 1.5),
          if (cover != null) ...[
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.ClipRRect(
                horizontalRadius: 6,
                verticalRadius: 6,
                child: pw.Image(cover, height: 240, fit: pw.BoxFit.contain),
              ),
            ),
            pw.SizedBox(height: 12),
          ],
          if (recipe.ingredients.isNotEmpty) ...[
            _sectionTitle('재료', accent),
            pw.TableHelper.fromTextArray(
              headers: const ['재료', '분량'],
              data: [
                for (final i in recipe.ingredients) [i.name, i.amountLabel],
              ],
              border: pw.TableBorder(
                horizontalInside: const pw.BorderSide(color: PdfColors.grey300, width: .5),
                bottom: const pw.BorderSide(color: PdfColors.grey300, width: .5),
              ),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
              cellStyle: const pw.TextStyle(fontSize: 11),
              columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(1)},
              cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'T = 큰술, t = 작은술',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
            pw.SizedBox(height: 14),
          ],
          if (recipe.blocks.isNotEmpty) _sectionTitle('만드는 법', accent),
          for (final block in recipe.blocks)
            ...switch (block) {
              // 줄 단위로 나눠야 긴 단락도 페이지를 넘겨 이어진다.
              TextBlock(:final text) => [
                for (final line in text.split('\n'))
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 4),
                    child: pw.Text(line, style: const pw.TextStyle(fontSize: 11, lineSpacing: 3)),
                  ),
                pw.SizedBox(height: 8),
              ],
              ImageBlock(:final photo) when images[photo] != null => [
                pw.Center(child: pw.Image(images[photo]!, height: 220, fit: pw.BoxFit.contain)),
                pw.SizedBox(height: 12),
              ],
              ImageBlock() => const <pw.Widget>[],
            },
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _sectionTitle(String text, PdfColor color) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: color),
    ),
  );

  static String fileNameFor(Recipe recipe) {
    final safe = recipe.title.replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), '_').trim();
    return '${safe.isEmpty ? 'recipe' : safe}.pdf';
  }

  /// 저장 위치를 사용자가 고르게 해서 PDF 를 저장한다. 취소하면 false.
  static Future<bool> save(Recipe recipe, {String? categoryName}) async {
    final bytes = await build(recipe, categoryName: categoryName);
    final uri = await FilePicker.saveFile(
      fileName: fileNameFor(recipe),
      bytes: bytes,
      mimeType: 'application/pdf',
      dialogTitle: 'PDF 저장',
    );
    // 웹은 다운로드로 저장되며 위치를 돌려주지 않는다.
    return uri != null || kIsWeb;
  }

  /// 공유 시트(카카오톡, 메일, 드라이브 등)로 PDF 를 보낸다.
  static Future<void> share(Recipe recipe, {String? categoryName, Rect? origin}) async {
    final bytes = await build(recipe, categoryName: categoryName);
    // 모바일은 임시 파일을 거쳐 공유 시트로, 웹은 Web Share API(미지원이면 다운로드)로 보낸다.
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
        fileNameOverrides: [fileNameFor(recipe)],
        subject: recipe.title,
        sharePositionOrigin: origin,
      ),
    );
  }
}
