import '../platform/web_database.dart';
import 'image_backend.dart';

Future<ImageBackend> createImageBackend({String? baseDirPath}) async =>
    SembastImageBackend.open(await webDatabase());
