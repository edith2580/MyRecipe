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

  static const _accent = PdfColor.fromInt(0xFFE8642C);
  static const _grey = PdfColors.grey600;
  static const _margin = pw.EdgeInsets.all(36);

  static Future<Uint8List> build(Recipe recipe, {String? categoryName}) async =>
      (await buildDocument(recipe, categoryName: categoryName)).save();

  /// PDF 구성
  /// - 1페이지: 메뉴 이름 + 대표 사진 (표지)
  /// - 2페이지: 재료 목록 (많으면 다음 페이지로 이어짐)
  /// - 그다음 페이지부터: 만드는 법 (글/이미지 단락 순서대로)
  @visibleForTesting
  static Future<pw.Document> buildDocument(Recipe recipe, {String? categoryName}) async {
    final theme = await _loadTheme();
    // 대표 사진과 본문 이미지를 미리 읽어 둔다 (없는 사진은 건너뜀)
    final images = <String, pw.MemoryImage>{};
    for (final name in recipe.photos) {
      final bytes = await ImageStorage.read(name);
      if (bytes != null && bytes.isNotEmpty) images[name] = pw.MemoryImage(bytes);
    }

    final doc = pw.Document(title: recipe.title, author: '나만의 레시피', theme: theme);
    doc.addPage(_coverPage(recipe, categoryName, images[recipe.coverPhoto]));
    doc.addPage(_sectionPages(recipe, '재료', _ingredientWidgets(recipe)));
    doc.addPage(_sectionPages(recipe, '만드는 법', _stepWidgets(recipe, images)));
    return doc;
  }

  /// 1페이지: 분류, 메뉴 이름, 날짜, 대표 사진
  static pw.Page _coverPage(Recipe recipe, String? categoryName, pw.MemoryImage? cover) => pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: _margin,
    build: (ctx) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(height: cover == null ? 220 : 24),
        if (categoryName != null)
          pw.Text(categoryName, style: const pw.TextStyle(color: _accent, fontSize: 13)),
        pw.SizedBox(height: 8),
        pw.Text(
          recipe.title,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 32, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          DateFormat('yyyy.MM.dd').format(recipe.updatedAt),
          style: const pw.TextStyle(fontSize: 10, color: _grey),
        ),
        pw.SizedBox(height: 16),
        pw.Container(width: 60, height: 2, color: _accent),
        if (cover != null) ...[
          pw.SizedBox(height: 28),
          // 남은 공간을 대표 사진으로 채운다 (비율 유지)
          pw.Expanded(
            child: pw.Center(
              child: pw.ClipRRect(
                horizontalRadius: 8,
                verticalRadius: 8,
                child: pw.Image(cover, fit: pw.BoxFit.contain),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  /// 2페이지 이후 공통: 맨 위에 메뉴 이름과 구역 제목, 맨 아래에 쪽 번호.
  /// MultiPage 라서 내용이 넘치면 다음 페이지로 이어진다.
  static pw.MultiPage _sectionPages(Recipe recipe, String title, List<pw.Widget> body) =>
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: _margin,
        header: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(recipe.title, style: const pw.TextStyle(fontSize: 10, color: _grey)),
            pw.SizedBox(height: 4),
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _accent),
            ),
            pw.Divider(color: _accent, thickness: 1.5),
            pw.SizedBox(height: 8),
          ],
        ),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: _grey),
          ),
        ),
        build: (ctx) => body.isEmpty ? [_emptyNote('$title 정보가 없어요.')] : body,
      );

  static List<pw.Widget> _ingredientWidgets(Recipe recipe) => [
    if (recipe.ingredients.isNotEmpty) ...[
      pw.TableHelper.fromTextArray(
        headers: const ['재료', '분량'],
        data: [
          for (final i in recipe.ingredients) [i.name, i.amountLabel],
        ],
        border: pw.TableBorder(
          horizontalInside: const pw.BorderSide(color: PdfColors.grey300, width: .5),
          bottom: const pw.BorderSide(color: PdfColors.grey300, width: .5),
        ),
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        cellStyle: const pw.TextStyle(fontSize: 12),
        columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(1)},
        cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
      pw.SizedBox(height: 6),
      pw.Text('T = 큰술, t = 작은술', style: const pw.TextStyle(fontSize: 9, color: _grey)),
    ],
  ];

  static List<pw.Widget> _stepWidgets(Recipe recipe, Map<String, pw.MemoryImage> images) => [
    for (final block in recipe.blocks)
      ...switch (block) {
        // 줄 단위로 나눠야 긴 단락도 페이지를 넘겨 이어진다.
        TextBlock(:final text) => [
          for (final line in text.split('\n'))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Text(line, style: const pw.TextStyle(fontSize: 12, lineSpacing: 3)),
            ),
          pw.SizedBox(height: 10),
        ],
        ImageBlock(:final photo) when images[photo] != null => [
          pw.Center(child: pw.Image(images[photo]!, height: 240, fit: pw.BoxFit.contain)),
          pw.SizedBox(height: 14),
        ],
        ImageBlock() => const <pw.Widget>[],
      },
  ];

  static pw.Widget _emptyNote(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 24),
    child: pw.Text(text, style: const pw.TextStyle(fontSize: 12, color: _grey)),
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
