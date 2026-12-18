import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/recipe.dart';
import 'image_storage.dart';

/// 레시피를 PDF 로 만들어 기기에 저장하거나 다른 앱으로 공유한다.
class PdfService {
  PdfService._();

  static pw.ThemeData? _theme;

  /// 한글 표시를 위해 한글 폰트가 필요하다.
  /// assets/fonts/NotoSansKR-Regular.ttf(·Bold.ttf)가 있으면 그것을 쓰고(오프라인 가능),
  /// 없으면 Google Fonts 에서 한 번 내려받아 캐시해 쓴다.
  static Future<pw.ThemeData> _loadTheme() async {
    if (_theme != null) return _theme!;
    pw.Font base;
    pw.Font bold;
    try {
      base = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf'));
      try {
        bold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansKR-Bold.ttf'));
      } catch (_) {
        bold = base;
      }
    } catch (_) {
      base = await PdfGoogleFonts.notoSansKRRegular();
      bold = await PdfGoogleFonts.notoSansKRBold();
    }
    return _theme = pw.ThemeData.withFont(base: base, bold: bold);
  }

  static Future<Uint8List> build(Recipe recipe, {String? categoryName}) async {
    final theme = await _loadTheme();
    final accent = PdfColor.fromHex('#E8642C');
    final images = <pw.MemoryImage>[];
    for (final name in recipe.photos) {
      final f = ImageStorage.fileFor(name);
      if (await f.exists()) images.add(pw.MemoryImage(await f.readAsBytes()));
    }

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
          if (images.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.ClipRRect(
                horizontalRadius: 6,
                verticalRadius: 6,
                child: pw.Image(images.first, height: 240, fit: pw.BoxFit.contain),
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
          if (recipe.content.trim().isNotEmpty) ...[
            _sectionTitle('만드는 법', accent),
            for (final para in recipe.content.trim().split('\n'))
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(para, style: const pw.TextStyle(fontSize: 11, lineSpacing: 3)),
              ),
          ],
          if (images.length > 1) ...[
            pw.SizedBox(height: 14),
            _sectionTitle('사진', accent),
            pw.Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final img in images.skip(1))
                  pw.Image(img, width: 160, height: 160, fit: pw.BoxFit.cover),
              ],
            ),
          ],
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
    return uri != null;
  }

  /// 공유 시트(카카오톡, 메일, 드라이브 등)로 PDF 를 보낸다.
  static Future<void> share(Recipe recipe, {String? categoryName, Rect? origin}) async {
    final bytes = await build(recipe, categoryName: categoryName);
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileNameFor(recipe)));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: recipe.title,
        sharePositionOrigin: origin,
      ),
    );
  }
}
