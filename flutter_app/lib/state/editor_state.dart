/// MekanZeka Application State — Editor Groups & Tabs
enum EditorSplitDirection { horizontal, vertical }

/// User overrides for the code editor surface.
///
/// `null` fields mean “follow [EditorCapabilities] / theme defaults for this
/// form factor”. Non-null values are explicit user choices and are persisted.
class EditorPreferences {
  const EditorPreferences({
    this.wordWrap,
    this.showLineNumbers,
    this.fontSize,
    this.tabSize,
    this.showMinimap,
  });

  /// When null, platform capability decides (mobile on, desktop off).
  final bool? wordWrap;

  /// When null, platform capability decides (mobile off, desktop on).
  final bool? showLineNumbers;

  /// Editor body font size in logical pixels. When null, theme code style.
  /// Clamped to [minFontSize]–[maxFontSize] on write.
  final double? fontSize;

  /// Tab width in spaces. When null, defaults to [defaultTabSize].
  final int? tabSize;

  /// When null, minimap stays off (not yet a platform default).
  final bool? showMinimap;

  static const double minFontSize = 11;
  static const double maxFontSize = 22;
  static const double defaultFontSize = 13.5;
  static const int defaultTabSize = 4;
  static const EditorPreferences defaults = EditorPreferences();

  static double? _clampFontSize(double? v) {
    if (v == null) return null;
    return v.clamp(minFontSize, maxFontSize);
  }

  static int? _clampTabSize(int? v) {
    if (v == null) return null;
    return v.clamp(2, 8);
  }

  EditorPreferences copyWith({
    bool? wordWrap,
    bool? showLineNumbers,
    double? fontSize,
    int? tabSize,
    bool? showMinimap,
    bool clearWordWrap = false,
    bool clearShowLineNumbers = false,
    bool clearFontSize = false,
    bool clearTabSize = false,
    bool clearShowMinimap = false,
  }) {
    return EditorPreferences(
      wordWrap: clearWordWrap ? null : (wordWrap ?? this.wordWrap),
      showLineNumbers: clearShowLineNumbers
          ? null
          : (showLineNumbers ?? this.showLineNumbers),
      fontSize: clearFontSize ? null : _clampFontSize(fontSize ?? this.fontSize),
      tabSize: clearTabSize ? null : _clampTabSize(tabSize ?? this.tabSize),
      showMinimap:
          clearShowMinimap ? null : (showMinimap ?? this.showMinimap),
    );
  }

  Map<String, dynamic> toJson() => {
        if (wordWrap != null) 'wordWrap': wordWrap,
        if (showLineNumbers != null) 'showLineNumbers': showLineNumbers,
        if (fontSize != null) 'fontSize': fontSize,
        if (tabSize != null) 'tabSize': tabSize,
        if (showMinimap != null) 'showMinimap': showMinimap,
      };

  factory EditorPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const EditorPreferences();
    final rawFont = json['fontSize'];
    final rawTab = json['tabSize'];
    return EditorPreferences(
      wordWrap: json['wordWrap'] as bool?,
      showLineNumbers: json['showLineNumbers'] as bool?,
      fontSize: rawFont is num ? _clampFontSize(rawFont.toDouble()) : null,
      tabSize: rawTab is num ? _clampTabSize(rawTab.toInt()) : null,
      showMinimap: json['showMinimap'] as bool?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EditorPreferences &&
          wordWrap == other.wordWrap &&
          showLineNumbers == other.showLineNumbers &&
          fontSize == other.fontSize &&
          tabSize == other.tabSize &&
          showMinimap == other.showMinimap;

  @override
  int get hashCode =>
      Object.hash(wordWrap, showLineNumbers, fontSize, tabSize, showMinimap);
}

class EditorState {
  const EditorState({
    this.groups = const [EditorGroupState()],
    this.activeGroupIndex = 0,
    this.splitDirection = EditorSplitDirection.horizontal,
    this.preferences = const EditorPreferences(),
  });

  final List<EditorGroupState> groups;
  final int activeGroupIndex;
  final EditorSplitDirection splitDirection;
  final EditorPreferences preferences;

  EditorGroupState get activeGroup => groups.isEmpty
      ? const EditorGroupState()
      : groups[activeGroupIndex.clamp(0, groups.length - 1)];

  EditorState copyWith({
    List<EditorGroupState>? groups,
    int? activeGroupIndex,
    EditorSplitDirection? splitDirection,
    EditorPreferences? preferences,
  }) {
    return EditorState(
      groups: groups ?? this.groups,
      activeGroupIndex: activeGroupIndex ?? this.activeGroupIndex,
      splitDirection: splitDirection ?? this.splitDirection,
      preferences: preferences ?? this.preferences,
    );
  }

  EditorState openFile(String path, {bool preview = false}) {
    final group = activeGroup;
    final existing = group.tabs.indexWhere((t) => t.path == path);
    if (existing >= 0) {
      return _updateActiveGroup(group.copyWith(activeTabIndex: existing));
    }
    final tab = EditorTabState(id: path, path: path, isPreview: preview);
    final tabs = preview
        ? [...group.tabs.where((t) => !t.isPreview), tab]
        : [...group.tabs, tab];
    return _updateActiveGroup(
      group.copyWith(tabs: tabs, activeTabIndex: tabs.length - 1),
    );
  }

  /// Close tab at [tabIndex] in [groupIndex].
  /// Active tab selection is deterministic:
  /// - closing a tab before the active → active index shifts left by 1
  /// - closing the active tab → same index (next file) or previous if last
  /// - closing a tab after the active → active index unchanged
  EditorState closeTab(int groupIndex, int tabIndex) {
    if (groupIndex < 0 || groupIndex >= groups.length) return this;
    final group = groups[groupIndex];
    if (tabIndex < 0 || tabIndex >= group.tabs.length) return this;
    final tabs = [...group.tabs]..removeAt(tabIndex);

    int newActive;
    if (tabs.isEmpty) {
      newActive = 0;
    } else if (tabIndex < group.activeTabIndex) {
      newActive = group.activeTabIndex - 1;
    } else if (tabIndex == group.activeTabIndex) {
      // Prefer the tab that slides into this index; else previous.
      newActive = tabIndex.clamp(0, tabs.length - 1);
    } else {
      newActive = group.activeTabIndex;
    }
    newActive = newActive.clamp(0, tabs.isEmpty ? 0 : tabs.length - 1);

    final newGroups = [...groups];
    newGroups[groupIndex] = group.copyWith(tabs: tabs, activeTabIndex: newActive);
    final filtered = newGroups.where((g) => g.tabs.isNotEmpty).toList();
    final result = filtered.isEmpty ? [const EditorGroupState()] : filtered;
    return copyWith(
      groups: result,
      activeGroupIndex: activeGroupIndex.clamp(0, result.length - 1),
    );
  }

  /// Whether [path] is still open in any group.
  bool isPathOpen(String path) {
    for (final g in groups) {
      for (final t in g.tabs) {
        if (t.path == path) return true;
      }
    }
    return false;
  }

  EditorState closeActiveTab() =>
      closeTab(activeGroupIndex, activeGroup.activeTabIndex);

  EditorState nextTab() {
    final group = activeGroup;
    if (group.tabs.length < 2) return this;
    final next = (group.activeTabIndex + 1) % group.tabs.length;
    return _updateActiveGroup(group.copyWith(activeTabIndex: next));
  }

  EditorState previousTab() {
    final group = activeGroup;
    if (group.tabs.length < 2) return this;
    final prev = (group.activeTabIndex - 1 + group.tabs.length) % group.tabs.length;
    return _updateActiveGroup(group.copyWith(activeTabIndex: prev));
  }

  EditorState split() {
    final active = activeGroup;
    final tab = active.activeTab;
    if (tab == null) return this;
    final newGroup = EditorGroupState(tabs: [tab], activeTabIndex: 0);
    return copyWith(groups: [...groups, newGroup], activeGroupIndex: groups.length);
  }

  EditorState _updateActiveGroup(EditorGroupState group) {
    final newGroups = [...groups];
    newGroups[activeGroupIndex] = group;
    return copyWith(groups: newGroups);
  }

  Map<String, dynamic> toJson() => {
        'groups': groups.map((g) => g.toJson()).toList(),
        'activeGroupIndex': activeGroupIndex,
        'splitDirection': splitDirection.name,
        'preferences': preferences.toJson(),
      };

  factory EditorState.fromJson(Map<String, dynamic> json) {
    final rawGroups = json['groups'] as List<dynamic>?;
    return EditorState(
      groups: rawGroups == null || rawGroups.isEmpty
          ? const [EditorGroupState()]
          : rawGroups
              .map((e) => EditorGroupState.fromJson(e as Map<String, dynamic>))
              .toList(),
      activeGroupIndex: json['activeGroupIndex'] as int? ?? 0,
      splitDirection: EditorSplitDirection.values.firstWhere(
        (d) => d.name == json['splitDirection'],
        orElse: () => EditorSplitDirection.horizontal,
      ),
      preferences: EditorPreferences.fromJson(
        json['preferences'] as Map<String, dynamic>?,
      ),
    );
  }
}

class EditorGroupState {
  const EditorGroupState({this.tabs = const [], this.activeTabIndex = 0});
  final List<EditorTabState> tabs;
  final int activeTabIndex;
  EditorTabState? get activeTab =>
      tabs.isEmpty ? null : tabs[activeTabIndex.clamp(0, tabs.length - 1)];
  EditorGroupState copyWith({List<EditorTabState>? tabs, int? activeTabIndex}) =>
      EditorGroupState(tabs: tabs ?? this.tabs, activeTabIndex: activeTabIndex ?? this.activeTabIndex);
  Map<String, dynamic> toJson() => {'tabs': tabs.map((t) => t.toJson()).toList(), 'activeTabIndex': activeTabIndex};
  factory EditorGroupState.fromJson(Map<String, dynamic> json) {
    final rawTabs = json['tabs'] as List<dynamic>?;
    return EditorGroupState(
      tabs: rawTabs == null ? const [] : rawTabs.map((e) => EditorTabState.fromJson(e as Map<String, dynamic>)).toList(),
      activeTabIndex: json['activeTabIndex'] as int? ?? 0,
    );
  }
}

class EditorTabState {
  const EditorTabState({required this.id, required this.path, this.isDirty = false, this.isPreview = false, this.isPinned = false});
  final String id;
  final String path;
  final bool isDirty;
  final bool isPreview;
  final bool isPinned;
  String get fileName {
    final parts = path.replaceAll(r'\\', '/').split('/');
    return parts.isEmpty ? path : parts.last;
  }
  EditorTabState copyWith({String? id, String? path, bool? isDirty, bool? isPreview, bool? isPinned}) =>
      EditorTabState(id: id ?? this.id, path: path ?? this.path, isDirty: isDirty ?? this.isDirty, isPreview: isPreview ?? this.isPreview, isPinned: isPinned ?? this.isPinned);
  Map<String, dynamic> toJson() => {'id': id, 'path': path, 'isDirty': isDirty, 'isPreview': isPreview, 'isPinned': isPinned};
  factory EditorTabState.fromJson(Map<String, dynamic> json) => EditorTabState(
        id: json['id'] as String? ?? '', path: json['path'] as String? ?? '',
        isDirty: json['isDirty'] as bool? ?? false, isPreview: json['isPreview'] as bool? ?? false,
        isPinned: json['isPinned'] as bool? ?? false);
}
