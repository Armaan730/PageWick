// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $DocumentsTable extends Documents
    with TableInfo<$DocumentsTable, Document> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DocumentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _hashMeta = const VerificationMeta('hash');
  @override
  late final GeneratedColumn<String> hash = GeneratedColumn<String>(
    'hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<SourceKind, String> sourceKind =
      GeneratedColumn<String>(
        'source_kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<SourceKind>($DocumentsTable.$convertersourceKind);
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mtimeMeta = const VerificationMeta('mtime');
  @override
  late final GeneratedColumn<DateTime> mtime = GeneratedColumn<DateTime>(
    'mtime',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pageCountMeta = const VerificationMeta(
    'pageCount',
  );
  @override
  late final GeneratedColumn<int> pageCount = GeneratedColumn<int>(
    'page_count',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hasTextLayerMeta = const VerificationMeta(
    'hasTextLayer',
  );
  @override
  late final GeneratedColumn<bool> hasTextLayer = GeneratedColumn<bool>(
    'has_text_layer',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_text_layer" IN (0, 1))',
    ),
  );
  static const VerificationMeta _isEncryptedMeta = const VerificationMeta(
    'isEncrypted',
  );
  @override
  late final GeneratedColumn<bool> isEncrypted = GeneratedColumn<bool>(
    'is_encrypted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_encrypted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastOpenedAtMeta = const VerificationMeta(
    'lastOpenedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastOpenedAt = GeneratedColumn<DateTime>(
    'last_opened_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastPageMeta = const VerificationMeta(
    'lastPage',
  );
  @override
  late final GeneratedColumn<int> lastPage = GeneratedColumn<int>(
    'last_page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _lastZoomMeta = const VerificationMeta(
    'lastZoom',
  );
  @override
  late final GeneratedColumn<double> lastZoom = GeneratedColumn<double>(
    'last_zoom',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<ScrollMode?, String> scrollMode =
      GeneratedColumn<String>(
        'scroll_mode',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      ).withConverter<ScrollMode?>($DocumentsTable.$converterscrollModen);
  static const VerificationMeta _thumbPathMeta = const VerificationMeta(
    'thumbPath',
  );
  @override
  late final GeneratedColumn<String> thumbPath = GeneratedColumn<String>(
    'thumb_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isFavoriteMeta = const VerificationMeta(
    'isFavorite',
  );
  @override
  late final GeneratedColumn<bool> isFavorite = GeneratedColumn<bool>(
    'is_favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    hash,
    path,
    sourceKind,
    displayName,
    sizeBytes,
    mtime,
    pageCount,
    hasTextLayer,
    isEncrypted,
    lastOpenedAt,
    lastPage,
    lastZoom,
    scrollMode,
    thumbPath,
    isFavorite,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'documents';
  @override
  VerificationContext validateIntegrity(
    Insertable<Document> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('hash')) {
      context.handle(
        _hashMeta,
        hash.isAcceptableOrUnknown(data['hash']!, _hashMeta),
      );
    } else if (isInserting) {
      context.missing(_hashMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeBytesMeta);
    }
    if (data.containsKey('mtime')) {
      context.handle(
        _mtimeMeta,
        mtime.isAcceptableOrUnknown(data['mtime']!, _mtimeMeta),
      );
    } else if (isInserting) {
      context.missing(_mtimeMeta);
    }
    if (data.containsKey('page_count')) {
      context.handle(
        _pageCountMeta,
        pageCount.isAcceptableOrUnknown(data['page_count']!, _pageCountMeta),
      );
    }
    if (data.containsKey('has_text_layer')) {
      context.handle(
        _hasTextLayerMeta,
        hasTextLayer.isAcceptableOrUnknown(
          data['has_text_layer']!,
          _hasTextLayerMeta,
        ),
      );
    }
    if (data.containsKey('is_encrypted')) {
      context.handle(
        _isEncryptedMeta,
        isEncrypted.isAcceptableOrUnknown(
          data['is_encrypted']!,
          _isEncryptedMeta,
        ),
      );
    }
    if (data.containsKey('last_opened_at')) {
      context.handle(
        _lastOpenedAtMeta,
        lastOpenedAt.isAcceptableOrUnknown(
          data['last_opened_at']!,
          _lastOpenedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_page')) {
      context.handle(
        _lastPageMeta,
        lastPage.isAcceptableOrUnknown(data['last_page']!, _lastPageMeta),
      );
    }
    if (data.containsKey('last_zoom')) {
      context.handle(
        _lastZoomMeta,
        lastZoom.isAcceptableOrUnknown(data['last_zoom']!, _lastZoomMeta),
      );
    }
    if (data.containsKey('thumb_path')) {
      context.handle(
        _thumbPathMeta,
        thumbPath.isAcceptableOrUnknown(data['thumb_path']!, _thumbPathMeta),
      );
    }
    if (data.containsKey('is_favorite')) {
      context.handle(
        _isFavoriteMeta,
        isFavorite.isAcceptableOrUnknown(data['is_favorite']!, _isFavoriteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {hash};
  @override
  Document map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Document(
      hash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hash'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      sourceKind: $DocumentsTable.$convertersourceKind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}source_kind'],
        )!,
      ),
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      )!,
      mtime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}mtime'],
      )!,
      pageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_count'],
      ),
      hasTextLayer: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_text_layer'],
      ),
      isEncrypted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_encrypted'],
      )!,
      lastOpenedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_opened_at'],
      ),
      lastPage: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_page'],
      )!,
      lastZoom: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}last_zoom'],
      ),
      scrollMode: $DocumentsTable.$converterscrollModen.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}scroll_mode'],
        ),
      ),
      thumbPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumb_path'],
      ),
      isFavorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_favorite'],
      )!,
    );
  }

  @override
  $DocumentsTable createAlias(String alias) {
    return $DocumentsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<SourceKind, String, String> $convertersourceKind =
      const EnumNameConverter<SourceKind>(SourceKind.values);
  static JsonTypeConverter2<ScrollMode, String, String> $converterscrollMode =
      const EnumNameConverter<ScrollMode>(ScrollMode.values);
  static JsonTypeConverter2<ScrollMode?, String?, String?>
  $converterscrollModen = JsonTypeConverter2.asNullable($converterscrollMode);
}

class Document extends DataClass implements Insertable<Document> {
  final String hash;
  final String path;
  final SourceKind sourceKind;
  final String displayName;
  final int sizeBytes;
  final DateTime mtime;
  final int? pageCount;
  final bool? hasTextLayer;
  final bool isEncrypted;
  final DateTime? lastOpenedAt;
  final int lastPage;
  final double? lastZoom;
  final ScrollMode? scrollMode;
  final String? thumbPath;
  final bool isFavorite;
  const Document({
    required this.hash,
    required this.path,
    required this.sourceKind,
    required this.displayName,
    required this.sizeBytes,
    required this.mtime,
    this.pageCount,
    this.hasTextLayer,
    required this.isEncrypted,
    this.lastOpenedAt,
    required this.lastPage,
    this.lastZoom,
    this.scrollMode,
    this.thumbPath,
    required this.isFavorite,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['hash'] = Variable<String>(hash);
    map['path'] = Variable<String>(path);
    {
      map['source_kind'] = Variable<String>(
        $DocumentsTable.$convertersourceKind.toSql(sourceKind),
      );
    }
    map['display_name'] = Variable<String>(displayName);
    map['size_bytes'] = Variable<int>(sizeBytes);
    map['mtime'] = Variable<DateTime>(mtime);
    if (!nullToAbsent || pageCount != null) {
      map['page_count'] = Variable<int>(pageCount);
    }
    if (!nullToAbsent || hasTextLayer != null) {
      map['has_text_layer'] = Variable<bool>(hasTextLayer);
    }
    map['is_encrypted'] = Variable<bool>(isEncrypted);
    if (!nullToAbsent || lastOpenedAt != null) {
      map['last_opened_at'] = Variable<DateTime>(lastOpenedAt);
    }
    map['last_page'] = Variable<int>(lastPage);
    if (!nullToAbsent || lastZoom != null) {
      map['last_zoom'] = Variable<double>(lastZoom);
    }
    if (!nullToAbsent || scrollMode != null) {
      map['scroll_mode'] = Variable<String>(
        $DocumentsTable.$converterscrollModen.toSql(scrollMode),
      );
    }
    if (!nullToAbsent || thumbPath != null) {
      map['thumb_path'] = Variable<String>(thumbPath);
    }
    map['is_favorite'] = Variable<bool>(isFavorite);
    return map;
  }

  DocumentsCompanion toCompanion(bool nullToAbsent) {
    return DocumentsCompanion(
      hash: Value(hash),
      path: Value(path),
      sourceKind: Value(sourceKind),
      displayName: Value(displayName),
      sizeBytes: Value(sizeBytes),
      mtime: Value(mtime),
      pageCount: pageCount == null && nullToAbsent
          ? const Value.absent()
          : Value(pageCount),
      hasTextLayer: hasTextLayer == null && nullToAbsent
          ? const Value.absent()
          : Value(hasTextLayer),
      isEncrypted: Value(isEncrypted),
      lastOpenedAt: lastOpenedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastOpenedAt),
      lastPage: Value(lastPage),
      lastZoom: lastZoom == null && nullToAbsent
          ? const Value.absent()
          : Value(lastZoom),
      scrollMode: scrollMode == null && nullToAbsent
          ? const Value.absent()
          : Value(scrollMode),
      thumbPath: thumbPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbPath),
      isFavorite: Value(isFavorite),
    );
  }

  factory Document.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Document(
      hash: serializer.fromJson<String>(json['hash']),
      path: serializer.fromJson<String>(json['path']),
      sourceKind: $DocumentsTable.$convertersourceKind.fromJson(
        serializer.fromJson<String>(json['sourceKind']),
      ),
      displayName: serializer.fromJson<String>(json['displayName']),
      sizeBytes: serializer.fromJson<int>(json['sizeBytes']),
      mtime: serializer.fromJson<DateTime>(json['mtime']),
      pageCount: serializer.fromJson<int?>(json['pageCount']),
      hasTextLayer: serializer.fromJson<bool?>(json['hasTextLayer']),
      isEncrypted: serializer.fromJson<bool>(json['isEncrypted']),
      lastOpenedAt: serializer.fromJson<DateTime?>(json['lastOpenedAt']),
      lastPage: serializer.fromJson<int>(json['lastPage']),
      lastZoom: serializer.fromJson<double?>(json['lastZoom']),
      scrollMode: $DocumentsTable.$converterscrollModen.fromJson(
        serializer.fromJson<String?>(json['scrollMode']),
      ),
      thumbPath: serializer.fromJson<String?>(json['thumbPath']),
      isFavorite: serializer.fromJson<bool>(json['isFavorite']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'hash': serializer.toJson<String>(hash),
      'path': serializer.toJson<String>(path),
      'sourceKind': serializer.toJson<String>(
        $DocumentsTable.$convertersourceKind.toJson(sourceKind),
      ),
      'displayName': serializer.toJson<String>(displayName),
      'sizeBytes': serializer.toJson<int>(sizeBytes),
      'mtime': serializer.toJson<DateTime>(mtime),
      'pageCount': serializer.toJson<int?>(pageCount),
      'hasTextLayer': serializer.toJson<bool?>(hasTextLayer),
      'isEncrypted': serializer.toJson<bool>(isEncrypted),
      'lastOpenedAt': serializer.toJson<DateTime?>(lastOpenedAt),
      'lastPage': serializer.toJson<int>(lastPage),
      'lastZoom': serializer.toJson<double?>(lastZoom),
      'scrollMode': serializer.toJson<String?>(
        $DocumentsTable.$converterscrollModen.toJson(scrollMode),
      ),
      'thumbPath': serializer.toJson<String?>(thumbPath),
      'isFavorite': serializer.toJson<bool>(isFavorite),
    };
  }

  Document copyWith({
    String? hash,
    String? path,
    SourceKind? sourceKind,
    String? displayName,
    int? sizeBytes,
    DateTime? mtime,
    Value<int?> pageCount = const Value.absent(),
    Value<bool?> hasTextLayer = const Value.absent(),
    bool? isEncrypted,
    Value<DateTime?> lastOpenedAt = const Value.absent(),
    int? lastPage,
    Value<double?> lastZoom = const Value.absent(),
    Value<ScrollMode?> scrollMode = const Value.absent(),
    Value<String?> thumbPath = const Value.absent(),
    bool? isFavorite,
  }) => Document(
    hash: hash ?? this.hash,
    path: path ?? this.path,
    sourceKind: sourceKind ?? this.sourceKind,
    displayName: displayName ?? this.displayName,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    mtime: mtime ?? this.mtime,
    pageCount: pageCount.present ? pageCount.value : this.pageCount,
    hasTextLayer: hasTextLayer.present ? hasTextLayer.value : this.hasTextLayer,
    isEncrypted: isEncrypted ?? this.isEncrypted,
    lastOpenedAt: lastOpenedAt.present ? lastOpenedAt.value : this.lastOpenedAt,
    lastPage: lastPage ?? this.lastPage,
    lastZoom: lastZoom.present ? lastZoom.value : this.lastZoom,
    scrollMode: scrollMode.present ? scrollMode.value : this.scrollMode,
    thumbPath: thumbPath.present ? thumbPath.value : this.thumbPath,
    isFavorite: isFavorite ?? this.isFavorite,
  );
  Document copyWithCompanion(DocumentsCompanion data) {
    return Document(
      hash: data.hash.present ? data.hash.value : this.hash,
      path: data.path.present ? data.path.value : this.path,
      sourceKind: data.sourceKind.present
          ? data.sourceKind.value
          : this.sourceKind,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      mtime: data.mtime.present ? data.mtime.value : this.mtime,
      pageCount: data.pageCount.present ? data.pageCount.value : this.pageCount,
      hasTextLayer: data.hasTextLayer.present
          ? data.hasTextLayer.value
          : this.hasTextLayer,
      isEncrypted: data.isEncrypted.present
          ? data.isEncrypted.value
          : this.isEncrypted,
      lastOpenedAt: data.lastOpenedAt.present
          ? data.lastOpenedAt.value
          : this.lastOpenedAt,
      lastPage: data.lastPage.present ? data.lastPage.value : this.lastPage,
      lastZoom: data.lastZoom.present ? data.lastZoom.value : this.lastZoom,
      scrollMode: data.scrollMode.present
          ? data.scrollMode.value
          : this.scrollMode,
      thumbPath: data.thumbPath.present ? data.thumbPath.value : this.thumbPath,
      isFavorite: data.isFavorite.present
          ? data.isFavorite.value
          : this.isFavorite,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Document(')
          ..write('hash: $hash, ')
          ..write('path: $path, ')
          ..write('sourceKind: $sourceKind, ')
          ..write('displayName: $displayName, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('mtime: $mtime, ')
          ..write('pageCount: $pageCount, ')
          ..write('hasTextLayer: $hasTextLayer, ')
          ..write('isEncrypted: $isEncrypted, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('lastPage: $lastPage, ')
          ..write('lastZoom: $lastZoom, ')
          ..write('scrollMode: $scrollMode, ')
          ..write('thumbPath: $thumbPath, ')
          ..write('isFavorite: $isFavorite')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    hash,
    path,
    sourceKind,
    displayName,
    sizeBytes,
    mtime,
    pageCount,
    hasTextLayer,
    isEncrypted,
    lastOpenedAt,
    lastPage,
    lastZoom,
    scrollMode,
    thumbPath,
    isFavorite,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Document &&
          other.hash == this.hash &&
          other.path == this.path &&
          other.sourceKind == this.sourceKind &&
          other.displayName == this.displayName &&
          other.sizeBytes == this.sizeBytes &&
          other.mtime == this.mtime &&
          other.pageCount == this.pageCount &&
          other.hasTextLayer == this.hasTextLayer &&
          other.isEncrypted == this.isEncrypted &&
          other.lastOpenedAt == this.lastOpenedAt &&
          other.lastPage == this.lastPage &&
          other.lastZoom == this.lastZoom &&
          other.scrollMode == this.scrollMode &&
          other.thumbPath == this.thumbPath &&
          other.isFavorite == this.isFavorite);
}

class DocumentsCompanion extends UpdateCompanion<Document> {
  final Value<String> hash;
  final Value<String> path;
  final Value<SourceKind> sourceKind;
  final Value<String> displayName;
  final Value<int> sizeBytes;
  final Value<DateTime> mtime;
  final Value<int?> pageCount;
  final Value<bool?> hasTextLayer;
  final Value<bool> isEncrypted;
  final Value<DateTime?> lastOpenedAt;
  final Value<int> lastPage;
  final Value<double?> lastZoom;
  final Value<ScrollMode?> scrollMode;
  final Value<String?> thumbPath;
  final Value<bool> isFavorite;
  final Value<int> rowid;
  const DocumentsCompanion({
    this.hash = const Value.absent(),
    this.path = const Value.absent(),
    this.sourceKind = const Value.absent(),
    this.displayName = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.mtime = const Value.absent(),
    this.pageCount = const Value.absent(),
    this.hasTextLayer = const Value.absent(),
    this.isEncrypted = const Value.absent(),
    this.lastOpenedAt = const Value.absent(),
    this.lastPage = const Value.absent(),
    this.lastZoom = const Value.absent(),
    this.scrollMode = const Value.absent(),
    this.thumbPath = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DocumentsCompanion.insert({
    required String hash,
    required String path,
    required SourceKind sourceKind,
    required String displayName,
    required int sizeBytes,
    required DateTime mtime,
    this.pageCount = const Value.absent(),
    this.hasTextLayer = const Value.absent(),
    this.isEncrypted = const Value.absent(),
    this.lastOpenedAt = const Value.absent(),
    this.lastPage = const Value.absent(),
    this.lastZoom = const Value.absent(),
    this.scrollMode = const Value.absent(),
    this.thumbPath = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : hash = Value(hash),
       path = Value(path),
       sourceKind = Value(sourceKind),
       displayName = Value(displayName),
       sizeBytes = Value(sizeBytes),
       mtime = Value(mtime);
  static Insertable<Document> custom({
    Expression<String>? hash,
    Expression<String>? path,
    Expression<String>? sourceKind,
    Expression<String>? displayName,
    Expression<int>? sizeBytes,
    Expression<DateTime>? mtime,
    Expression<int>? pageCount,
    Expression<bool>? hasTextLayer,
    Expression<bool>? isEncrypted,
    Expression<DateTime>? lastOpenedAt,
    Expression<int>? lastPage,
    Expression<double>? lastZoom,
    Expression<String>? scrollMode,
    Expression<String>? thumbPath,
    Expression<bool>? isFavorite,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (hash != null) 'hash': hash,
      if (path != null) 'path': path,
      if (sourceKind != null) 'source_kind': sourceKind,
      if (displayName != null) 'display_name': displayName,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (mtime != null) 'mtime': mtime,
      if (pageCount != null) 'page_count': pageCount,
      if (hasTextLayer != null) 'has_text_layer': hasTextLayer,
      if (isEncrypted != null) 'is_encrypted': isEncrypted,
      if (lastOpenedAt != null) 'last_opened_at': lastOpenedAt,
      if (lastPage != null) 'last_page': lastPage,
      if (lastZoom != null) 'last_zoom': lastZoom,
      if (scrollMode != null) 'scroll_mode': scrollMode,
      if (thumbPath != null) 'thumb_path': thumbPath,
      if (isFavorite != null) 'is_favorite': isFavorite,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DocumentsCompanion copyWith({
    Value<String>? hash,
    Value<String>? path,
    Value<SourceKind>? sourceKind,
    Value<String>? displayName,
    Value<int>? sizeBytes,
    Value<DateTime>? mtime,
    Value<int?>? pageCount,
    Value<bool?>? hasTextLayer,
    Value<bool>? isEncrypted,
    Value<DateTime?>? lastOpenedAt,
    Value<int>? lastPage,
    Value<double?>? lastZoom,
    Value<ScrollMode?>? scrollMode,
    Value<String?>? thumbPath,
    Value<bool>? isFavorite,
    Value<int>? rowid,
  }) {
    return DocumentsCompanion(
      hash: hash ?? this.hash,
      path: path ?? this.path,
      sourceKind: sourceKind ?? this.sourceKind,
      displayName: displayName ?? this.displayName,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mtime: mtime ?? this.mtime,
      pageCount: pageCount ?? this.pageCount,
      hasTextLayer: hasTextLayer ?? this.hasTextLayer,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      lastPage: lastPage ?? this.lastPage,
      lastZoom: lastZoom ?? this.lastZoom,
      scrollMode: scrollMode ?? this.scrollMode,
      thumbPath: thumbPath ?? this.thumbPath,
      isFavorite: isFavorite ?? this.isFavorite,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (hash.present) {
      map['hash'] = Variable<String>(hash.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (sourceKind.present) {
      map['source_kind'] = Variable<String>(
        $DocumentsTable.$convertersourceKind.toSql(sourceKind.value),
      );
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (mtime.present) {
      map['mtime'] = Variable<DateTime>(mtime.value);
    }
    if (pageCount.present) {
      map['page_count'] = Variable<int>(pageCount.value);
    }
    if (hasTextLayer.present) {
      map['has_text_layer'] = Variable<bool>(hasTextLayer.value);
    }
    if (isEncrypted.present) {
      map['is_encrypted'] = Variable<bool>(isEncrypted.value);
    }
    if (lastOpenedAt.present) {
      map['last_opened_at'] = Variable<DateTime>(lastOpenedAt.value);
    }
    if (lastPage.present) {
      map['last_page'] = Variable<int>(lastPage.value);
    }
    if (lastZoom.present) {
      map['last_zoom'] = Variable<double>(lastZoom.value);
    }
    if (scrollMode.present) {
      map['scroll_mode'] = Variable<String>(
        $DocumentsTable.$converterscrollModen.toSql(scrollMode.value),
      );
    }
    if (thumbPath.present) {
      map['thumb_path'] = Variable<String>(thumbPath.value);
    }
    if (isFavorite.present) {
      map['is_favorite'] = Variable<bool>(isFavorite.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DocumentsCompanion(')
          ..write('hash: $hash, ')
          ..write('path: $path, ')
          ..write('sourceKind: $sourceKind, ')
          ..write('displayName: $displayName, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('mtime: $mtime, ')
          ..write('pageCount: $pageCount, ')
          ..write('hasTextLayer: $hasTextLayer, ')
          ..write('isEncrypted: $isEncrypted, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('lastPage: $lastPage, ')
          ..write('lastZoom: $lastZoom, ')
          ..write('scrollMode: $scrollMode, ')
          ..write('thumbPath: $thumbPath, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppStateTable extends AppState
    with TableInfo<$AppStateTable, AppStateData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastOpenDocHashMeta = const VerificationMeta(
    'lastOpenDocHash',
  );
  @override
  late final GeneratedColumn<String> lastOpenDocHash = GeneratedColumn<String>(
    'last_open_doc_hash',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wasReadingMeta = const VerificationMeta(
    'wasReading',
  );
  @override
  late final GeneratedColumn<bool> wasReading = GeneratedColumn<bool>(
    'was_reading',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("was_reading" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [id, lastOpenDocHash, wasReading];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppStateData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_open_doc_hash')) {
      context.handle(
        _lastOpenDocHashMeta,
        lastOpenDocHash.isAcceptableOrUnknown(
          data['last_open_doc_hash']!,
          _lastOpenDocHashMeta,
        ),
      );
    }
    if (data.containsKey('was_reading')) {
      context.handle(
        _wasReadingMeta,
        wasReading.isAcceptableOrUnknown(data['was_reading']!, _wasReadingMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppStateData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      lastOpenDocHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_open_doc_hash'],
      ),
      wasReading: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}was_reading'],
      )!,
    );
  }

  @override
  $AppStateTable createAlias(String alias) {
    return $AppStateTable(attachedDatabase, alias);
  }
}

class AppStateData extends DataClass implements Insertable<AppStateData> {
  final int id;
  final String? lastOpenDocHash;
  final bool wasReading;
  const AppStateData({
    required this.id,
    this.lastOpenDocHash,
    required this.wasReading,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || lastOpenDocHash != null) {
      map['last_open_doc_hash'] = Variable<String>(lastOpenDocHash);
    }
    map['was_reading'] = Variable<bool>(wasReading);
    return map;
  }

  AppStateCompanion toCompanion(bool nullToAbsent) {
    return AppStateCompanion(
      id: Value(id),
      lastOpenDocHash: lastOpenDocHash == null && nullToAbsent
          ? const Value.absent()
          : Value(lastOpenDocHash),
      wasReading: Value(wasReading),
    );
  }

  factory AppStateData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppStateData(
      id: serializer.fromJson<int>(json['id']),
      lastOpenDocHash: serializer.fromJson<String?>(json['lastOpenDocHash']),
      wasReading: serializer.fromJson<bool>(json['wasReading']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastOpenDocHash': serializer.toJson<String?>(lastOpenDocHash),
      'wasReading': serializer.toJson<bool>(wasReading),
    };
  }

  AppStateData copyWith({
    int? id,
    Value<String?> lastOpenDocHash = const Value.absent(),
    bool? wasReading,
  }) => AppStateData(
    id: id ?? this.id,
    lastOpenDocHash: lastOpenDocHash.present
        ? lastOpenDocHash.value
        : this.lastOpenDocHash,
    wasReading: wasReading ?? this.wasReading,
  );
  AppStateData copyWithCompanion(AppStateCompanion data) {
    return AppStateData(
      id: data.id.present ? data.id.value : this.id,
      lastOpenDocHash: data.lastOpenDocHash.present
          ? data.lastOpenDocHash.value
          : this.lastOpenDocHash,
      wasReading: data.wasReading.present
          ? data.wasReading.value
          : this.wasReading,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppStateData(')
          ..write('id: $id, ')
          ..write('lastOpenDocHash: $lastOpenDocHash, ')
          ..write('wasReading: $wasReading')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, lastOpenDocHash, wasReading);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppStateData &&
          other.id == this.id &&
          other.lastOpenDocHash == this.lastOpenDocHash &&
          other.wasReading == this.wasReading);
}

class AppStateCompanion extends UpdateCompanion<AppStateData> {
  final Value<int> id;
  final Value<String?> lastOpenDocHash;
  final Value<bool> wasReading;
  const AppStateCompanion({
    this.id = const Value.absent(),
    this.lastOpenDocHash = const Value.absent(),
    this.wasReading = const Value.absent(),
  });
  AppStateCompanion.insert({
    this.id = const Value.absent(),
    this.lastOpenDocHash = const Value.absent(),
    this.wasReading = const Value.absent(),
  });
  static Insertable<AppStateData> custom({
    Expression<int>? id,
    Expression<String>? lastOpenDocHash,
    Expression<bool>? wasReading,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastOpenDocHash != null) 'last_open_doc_hash': lastOpenDocHash,
      if (wasReading != null) 'was_reading': wasReading,
    });
  }

  AppStateCompanion copyWith({
    Value<int>? id,
    Value<String?>? lastOpenDocHash,
    Value<bool>? wasReading,
  }) {
    return AppStateCompanion(
      id: id ?? this.id,
      lastOpenDocHash: lastOpenDocHash ?? this.lastOpenDocHash,
      wasReading: wasReading ?? this.wasReading,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastOpenDocHash.present) {
      map['last_open_doc_hash'] = Variable<String>(lastOpenDocHash.value);
    }
    if (wasReading.present) {
      map['was_reading'] = Variable<bool>(wasReading.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppStateCompanion(')
          ..write('id: $id, ')
          ..write('lastOpenDocHash: $lastOpenDocHash, ')
          ..write('wasReading: $wasReading')
          ..write(')'))
        .toString();
  }
}

class $BookmarksTable extends Bookmarks
    with TableInfo<$BookmarksTable, Bookmark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _hashMeta = const VerificationMeta('hash');
  @override
  late final GeneratedColumn<String> hash = GeneratedColumn<String>(
    'hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pageMeta = const VerificationMeta('page');
  @override
  late final GeneratedColumn<int> page = GeneratedColumn<int>(
    'page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [hash, page, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmarks';
  @override
  VerificationContext validateIntegrity(
    Insertable<Bookmark> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('hash')) {
      context.handle(
        _hashMeta,
        hash.isAcceptableOrUnknown(data['hash']!, _hashMeta),
      );
    } else if (isInserting) {
      context.missing(_hashMeta);
    }
    if (data.containsKey('page')) {
      context.handle(
        _pageMeta,
        page.isAcceptableOrUnknown(data['page']!, _pageMeta),
      );
    } else if (isInserting) {
      context.missing(_pageMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {hash, page};
  @override
  Bookmark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Bookmark(
      hash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hash'],
      )!,
      page: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $BookmarksTable createAlias(String alias) {
    return $BookmarksTable(attachedDatabase, alias);
  }
}

class Bookmark extends DataClass implements Insertable<Bookmark> {
  final String hash;

  /// 1-based, as everywhere else in the app.
  final int page;
  final DateTime createdAt;
  const Bookmark({
    required this.hash,
    required this.page,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['hash'] = Variable<String>(hash);
    map['page'] = Variable<int>(page);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  BookmarksCompanion toCompanion(bool nullToAbsent) {
    return BookmarksCompanion(
      hash: Value(hash),
      page: Value(page),
      createdAt: Value(createdAt),
    );
  }

  factory Bookmark.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Bookmark(
      hash: serializer.fromJson<String>(json['hash']),
      page: serializer.fromJson<int>(json['page']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'hash': serializer.toJson<String>(hash),
      'page': serializer.toJson<int>(page),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  Bookmark copyWith({String? hash, int? page, DateTime? createdAt}) => Bookmark(
    hash: hash ?? this.hash,
    page: page ?? this.page,
    createdAt: createdAt ?? this.createdAt,
  );
  Bookmark copyWithCompanion(BookmarksCompanion data) {
    return Bookmark(
      hash: data.hash.present ? data.hash.value : this.hash,
      page: data.page.present ? data.page.value : this.page,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Bookmark(')
          ..write('hash: $hash, ')
          ..write('page: $page, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(hash, page, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Bookmark &&
          other.hash == this.hash &&
          other.page == this.page &&
          other.createdAt == this.createdAt);
}

class BookmarksCompanion extends UpdateCompanion<Bookmark> {
  final Value<String> hash;
  final Value<int> page;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const BookmarksCompanion({
    this.hash = const Value.absent(),
    this.page = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookmarksCompanion.insert({
    required String hash,
    required int page,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : hash = Value(hash),
       page = Value(page),
       createdAt = Value(createdAt);
  static Insertable<Bookmark> custom({
    Expression<String>? hash,
    Expression<int>? page,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (hash != null) 'hash': hash,
      if (page != null) 'page': page,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookmarksCompanion copyWith({
    Value<String>? hash,
    Value<int>? page,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return BookmarksCompanion(
      hash: hash ?? this.hash,
      page: page ?? this.page,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (hash.present) {
      map['hash'] = Variable<String>(hash.value);
    }
    if (page.present) {
      map['page'] = Variable<int>(page.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksCompanion(')
          ..write('hash: $hash, ')
          ..write('page: $page, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $DocumentsTable documents = $DocumentsTable(this);
  late final $AppStateTable appState = $AppStateTable(this);
  late final $BookmarksTable bookmarks = $BookmarksTable(this);
  late final Index documentsPath = Index(
    'documents_path',
    'CREATE INDEX documents_path ON documents (path)',
  );
  late final Index documentsLastOpenedAt = Index(
    'documents_last_opened_at',
    'CREATE INDEX documents_last_opened_at ON documents (last_opened_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    documents,
    appState,
    bookmarks,
    documentsPath,
    documentsLastOpenedAt,
  ];
}

typedef $$DocumentsTableCreateCompanionBuilder = DocumentsCompanion Function({
  required String hash,
  required String path,
  required SourceKind sourceKind,
  required String displayName,
  required int sizeBytes,
  required DateTime mtime,
  Value<int?> pageCount,
  Value<bool?> hasTextLayer,
  Value<bool> isEncrypted,
  Value<DateTime?> lastOpenedAt,
  Value<int> lastPage,
  Value<double?> lastZoom,
  Value<ScrollMode?> scrollMode,
  Value<String?> thumbPath,
  Value<bool> isFavorite,
  Value<int> rowid,
});
typedef $$DocumentsTableUpdateCompanionBuilder = DocumentsCompanion Function({
  Value<String> hash,
  Value<String> path,
  Value<SourceKind> sourceKind,
  Value<String> displayName,
  Value<int> sizeBytes,
  Value<DateTime> mtime,
  Value<int?> pageCount,
  Value<bool?> hasTextLayer,
  Value<bool> isEncrypted,
  Value<DateTime?> lastOpenedAt,
  Value<int> lastPage,
  Value<double?> lastZoom,
  Value<ScrollMode?> scrollMode,
  Value<String?> thumbPath,
  Value<bool> isFavorite,
  Value<int> rowid,
});

class $$DocumentsTableFilterComposer
    extends Composer<_$AppDatabase, $DocumentsTable> {
  $$DocumentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<SourceKind, SourceKind, String>
  get sourceKind => $composableBuilder(
    column: $table.sourceKind,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get mtime => $composableBuilder(
    column: $table.mtime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasTextLayer => $composableBuilder(
    column: $table.hasTextLayer,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEncrypted => $composableBuilder(
    column: $table.isEncrypted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastPage => $composableBuilder(
    column: $table.lastPage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lastZoom => $composableBuilder(
    column: $table.lastZoom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<ScrollMode?, ScrollMode, String>
  get scrollMode => $composableBuilder(
    column: $table.scrollMode,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get thumbPath => $composableBuilder(
    column: $table.thumbPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DocumentsTableOrderingComposer
    extends Composer<_$AppDatabase, $DocumentsTable> {
  $$DocumentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceKind => $composableBuilder(
    column: $table.sourceKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get mtime => $composableBuilder(
    column: $table.mtime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasTextLayer => $composableBuilder(
    column: $table.hasTextLayer,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEncrypted => $composableBuilder(
    column: $table.isEncrypted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastPage => $composableBuilder(
    column: $table.lastPage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lastZoom => $composableBuilder(
    column: $table.lastZoom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scrollMode => $composableBuilder(
    column: $table.scrollMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbPath => $composableBuilder(
    column: $table.thumbPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DocumentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DocumentsTable> {
  $$DocumentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get hash =>
      $composableBuilder(column: $table.hash, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumnWithTypeConverter<SourceKind, String> get sourceKind =>
      $composableBuilder(
        column: $table.sourceKind,
        builder: (column) => column,
      );

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<DateTime> get mtime =>
      $composableBuilder(column: $table.mtime, builder: (column) => column);

  GeneratedColumn<int> get pageCount =>
      $composableBuilder(column: $table.pageCount, builder: (column) => column);

  GeneratedColumn<bool> get hasTextLayer => $composableBuilder(
    column: $table.hasTextLayer,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isEncrypted => $composableBuilder(
    column: $table.isEncrypted,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastPage =>
      $composableBuilder(column: $table.lastPage, builder: (column) => column);

  GeneratedColumn<double> get lastZoom =>
      $composableBuilder(column: $table.lastZoom, builder: (column) => column);

  GeneratedColumnWithTypeConverter<ScrollMode?, String> get scrollMode =>
      $composableBuilder(
        column: $table.scrollMode,
        builder: (column) => column,
      );

  GeneratedColumn<String> get thumbPath =>
      $composableBuilder(column: $table.thumbPath, builder: (column) => column);

  GeneratedColumn<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => column,
  );
}

class $$DocumentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DocumentsTable,
          Document,
          $$DocumentsTableFilterComposer,
          $$DocumentsTableOrderingComposer,
          $$DocumentsTableAnnotationComposer,
          $$DocumentsTableCreateCompanionBuilder,
          $$DocumentsTableUpdateCompanionBuilder,
          (Document, BaseReferences<_$AppDatabase, $DocumentsTable, Document>),
          Document,
          PrefetchHooks Function()
        > {
  $$DocumentsTableTableManager(_$AppDatabase db, $DocumentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DocumentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DocumentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DocumentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> hash = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<SourceKind> sourceKind = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<DateTime> mtime = const Value.absent(),
                Value<int?> pageCount = const Value.absent(),
                Value<bool?> hasTextLayer = const Value.absent(),
                Value<bool> isEncrypted = const Value.absent(),
                Value<DateTime?> lastOpenedAt = const Value.absent(),
                Value<int> lastPage = const Value.absent(),
                Value<double?> lastZoom = const Value.absent(),
                Value<ScrollMode?> scrollMode = const Value.absent(),
                Value<String?> thumbPath = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DocumentsCompanion(
                hash: hash,
                path: path,
                sourceKind: sourceKind,
                displayName: displayName,
                sizeBytes: sizeBytes,
                mtime: mtime,
                pageCount: pageCount,
                hasTextLayer: hasTextLayer,
                isEncrypted: isEncrypted,
                lastOpenedAt: lastOpenedAt,
                lastPage: lastPage,
                lastZoom: lastZoom,
                scrollMode: scrollMode,
                thumbPath: thumbPath,
                isFavorite: isFavorite,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String hash,
                required String path,
                required SourceKind sourceKind,
                required String displayName,
                required int sizeBytes,
                required DateTime mtime,
                Value<int?> pageCount = const Value.absent(),
                Value<bool?> hasTextLayer = const Value.absent(),
                Value<bool> isEncrypted = const Value.absent(),
                Value<DateTime?> lastOpenedAt = const Value.absent(),
                Value<int> lastPage = const Value.absent(),
                Value<double?> lastZoom = const Value.absent(),
                Value<ScrollMode?> scrollMode = const Value.absent(),
                Value<String?> thumbPath = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DocumentsCompanion.insert(
                hash: hash,
                path: path,
                sourceKind: sourceKind,
                displayName: displayName,
                sizeBytes: sizeBytes,
                mtime: mtime,
                pageCount: pageCount,
                hasTextLayer: hasTextLayer,
                isEncrypted: isEncrypted,
                lastOpenedAt: lastOpenedAt,
                lastPage: lastPage,
                lastZoom: lastZoom,
                scrollMode: scrollMode,
                thumbPath: thumbPath,
                isFavorite: isFavorite,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DocumentsTable, Document>(table),
                  BaseReferences<_$AppDatabase, $DocumentsTable, Document>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DocumentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DocumentsTable,
      Document,
      $$DocumentsTableFilterComposer,
      $$DocumentsTableOrderingComposer,
      $$DocumentsTableAnnotationComposer,
      $$DocumentsTableCreateCompanionBuilder,
      $$DocumentsTableUpdateCompanionBuilder,
      (Document, BaseReferences<_$AppDatabase, $DocumentsTable, Document>),
      Document,
      PrefetchHooks Function()
    >;
typedef $$AppStateTableCreateCompanionBuilder = AppStateCompanion Function({
  Value<int> id,
  Value<String?> lastOpenDocHash,
  Value<bool> wasReading,
});
typedef $$AppStateTableUpdateCompanionBuilder = AppStateCompanion Function({
  Value<int> id,
  Value<String?> lastOpenDocHash,
  Value<bool> wasReading,
});

class $$AppStateTableFilterComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastOpenDocHash => $composableBuilder(
    column: $table.lastOpenDocHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get wasReading => $composableBuilder(
    column: $table.wasReading,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppStateTableOrderingComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastOpenDocHash => $composableBuilder(
    column: $table.lastOpenDocHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get wasReading => $composableBuilder(
    column: $table.wasReading,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppStateTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lastOpenDocHash => $composableBuilder(
    column: $table.lastOpenDocHash,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get wasReading => $composableBuilder(
    column: $table.wasReading,
    builder: (column) => column,
  );
}

class $$AppStateTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppStateTable,
          AppStateData,
          $$AppStateTableFilterComposer,
          $$AppStateTableOrderingComposer,
          $$AppStateTableAnnotationComposer,
          $$AppStateTableCreateCompanionBuilder,
          $$AppStateTableUpdateCompanionBuilder,
          (
            AppStateData,
            BaseReferences<_$AppDatabase, $AppStateTable, AppStateData>,
          ),
          AppStateData,
          PrefetchHooks Function()
        > {
  $$AppStateTableTableManager(_$AppDatabase db, $AppStateTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> lastOpenDocHash = const Value.absent(),
                Value<bool> wasReading = const Value.absent(),
              }) => AppStateCompanion(
                id: id,
                lastOpenDocHash: lastOpenDocHash,
                wasReading: wasReading,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> lastOpenDocHash = const Value.absent(),
                Value<bool> wasReading = const Value.absent(),
              }) => AppStateCompanion.insert(
                id: id,
                lastOpenDocHash: lastOpenDocHash,
                wasReading: wasReading,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppStateTable, AppStateData>(table),
                  BaseReferences<_$AppDatabase, $AppStateTable, AppStateData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppStateTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppStateTable,
      AppStateData,
      $$AppStateTableFilterComposer,
      $$AppStateTableOrderingComposer,
      $$AppStateTableAnnotationComposer,
      $$AppStateTableCreateCompanionBuilder,
      $$AppStateTableUpdateCompanionBuilder,
      (
        AppStateData,
        BaseReferences<_$AppDatabase, $AppStateTable, AppStateData>,
      ),
      AppStateData,
      PrefetchHooks Function()
    >;
typedef $$BookmarksTableCreateCompanionBuilder = BookmarksCompanion Function({
  required String hash,
  required int page,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$BookmarksTableUpdateCompanionBuilder = BookmarksCompanion Function({
  Value<String> hash,
  Value<int> page,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

class $$BookmarksTableFilterComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$BookmarksTableOrderingComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get hash => $composableBuilder(
    column: $table.hash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BookmarksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get hash =>
      $composableBuilder(column: $table.hash, builder: (column) => column);

  GeneratedColumn<int> get page =>
      $composableBuilder(column: $table.page, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$BookmarksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookmarksTable,
          Bookmark,
          $$BookmarksTableFilterComposer,
          $$BookmarksTableOrderingComposer,
          $$BookmarksTableAnnotationComposer,
          $$BookmarksTableCreateCompanionBuilder,
          $$BookmarksTableUpdateCompanionBuilder,
          (Bookmark, BaseReferences<_$AppDatabase, $BookmarksTable, Bookmark>),
          Bookmark,
          PrefetchHooks Function()
        > {
  $$BookmarksTableTableManager(_$AppDatabase db, $BookmarksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> hash = const Value.absent(),
                Value<int> page = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookmarksCompanion(
                hash: hash,
                page: page,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String hash,
                required int page,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => BookmarksCompanion.insert(
                hash: hash,
                page: page,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BookmarksTable, Bookmark>(table),
                  BaseReferences<_$AppDatabase, $BookmarksTable, Bookmark>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BookmarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookmarksTable,
      Bookmark,
      $$BookmarksTableFilterComposer,
      $$BookmarksTableOrderingComposer,
      $$BookmarksTableAnnotationComposer,
      $$BookmarksTableCreateCompanionBuilder,
      $$BookmarksTableUpdateCompanionBuilder,
      (Bookmark, BaseReferences<_$AppDatabase, $BookmarksTable, Bookmark>),
      Bookmark,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$DocumentsTableTableManager get documents =>
      $$DocumentsTableTableManager(_db, _db.documents);
  $$AppStateTableTableManager get appState =>
      $$AppStateTableTableManager(_db, _db.appState);
  $$BookmarksTableTableManager get bookmarks =>
      $$BookmarksTableTableManager(_db, _db.bookmarks);
}
