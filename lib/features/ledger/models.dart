/// Token counts of one or more replies.
class Tokens {
  Tokens({
    this.replies = 0,
    this.input = 0,
    this.output = 0,
    this.cacheRead = 0,
    this.cacheWrite = 0,
  });

  int replies;
  int input;
  int output;
  int cacheRead;
  int cacheWrite;

  void add(Tokens o) {
    replies += o.replies;
    input += o.input;
    output += o.output;
    cacheRead += o.cacheRead;
    cacheWrite += o.cacheWrite;
  }

  List<int> toJson() => [replies, input, output, cacheRead, cacheWrite];

  factory Tokens.fromJson(List<Object?> j) => Tokens(
    replies: j[0] as int,
    input: j[1] as int,
    output: j[2] as int,
    cacheRead: j[3] as int,
    cacheWrite: j[4] as int,
  );
}

/// What one transcript used on one day, in one project, with one model.
class Bucket {
  Bucket(this.day, this.project, this.model, this.tokens);

  /// Local date, `2026-12-10`.
  final String day;

  /// Absolute path of the project.
  final String project;
  final String model;
  final Tokens tokens;

  List<Object?> toJson() => [day, project, model, tokens.toJson()];

  factory Bucket.fromJson(List<Object?> j) => Bucket(
    j[0] as String,
    j[1] as String,
    j[2] as String,
    Tokens.fromJson(j[3] as List<Object?>),
  );
}

class ToolUse {
  ToolUse(this.day, this.tool, this.count);

  final String day;
  final String tool;
  final int count;

  List<Object?> toJson() => [day, tool, count];

  factory ToolUse.fromJson(List<Object?> j) =>
      ToolUse(j[0] as String, j[1] as String, j[2] as int);
}

/// Size and modification time of a file, to notice that it changed.
class Stamp {
  const Stamp(this.size, this.modified);

  final int size;
  final int modified;

  @override
  bool operator ==(Object other) =>
      other is Stamp && other.size == size && other.modified == modified;

  @override
  int get hashCode => Object.hash(size, modified);
}

/// The numbers taken from one transcript file. Never holds conversation text.
class Transcript {
  Transcript({
    required this.key,
    required this.stamp,
    required this.first,
    required this.last,
    required this.buckets,
    required this.tools,
    required this.pullRequests,
  });

  /// The file's path without its project folder, which Claude Code may rename.
  final String key;
  final Stamp stamp;

  /// First and last reply, in milliseconds since the epoch.
  final int first;
  final int last;
  final List<Bucket> buckets;
  final List<ToolUse> tools;
  final List<String> pullRequests;

  /// Subagents keep their transcripts in a folder named after the session.
  String get session {
    final head = key.split('/').first;
    return head.endsWith('.jsonl') ? head.substring(0, head.length - 6) : head;
  }

  int get replies => buckets.fold(0, (n, b) => n + b.tokens.replies);

  Transcript withStamp(Stamp s) => Transcript(
    key: key,
    stamp: s,
    first: first,
    last: last,
    buckets: buckets,
    tools: tools,
    pullRequests: pullRequests,
  );

  Map<String, Object?> toJson() => {
    'key': key,
    'stamp': [stamp.size, stamp.modified],
    'span': [first, last],
    'buckets': [for (final b in buckets) b.toJson()],
    'tools': [for (final t in tools) t.toJson()],
    'prs': pullRequests,
  };

  factory Transcript.fromJson(Map<String, Object?> j) {
    final stamp = j['stamp'] as List<Object?>;
    final span = j['span'] as List<Object?>;
    return Transcript(
      key: j['key'] as String,
      stamp: Stamp(stamp[0] as int, stamp[1] as int),
      first: span[0] as int,
      last: span[1] as int,
      buckets: [
        for (final b in j['buckets'] as List<Object?>)
          Bucket.fromJson(b as List<Object?>),
      ],
      tools: [
        for (final t in j['tools'] as List<Object?>)
          ToolUse.fromJson(t as List<Object?>),
      ],
      pullRequests: (j['prs'] as List<Object?>).cast<String>(),
    );
  }
}

/// `2026-12-10` for the local day of [t].
String dayOf(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}';
}

/// Colors and sorting go by family, so a new version keeps its color.
enum ModelFamily { opus, sonnet, haiku, other }

ModelFamily familyOf(String model) {
  final words = modelId(model).split('-');
  if (words.first != 'claude') return ModelFamily.other;
  if (words.contains('opus')) return ModelFamily.opus;
  if (words.contains('sonnet')) return ModelFamily.sonnet;
  if (words.contains('haiku')) return ModelFamily.haiku;
  return ModelFamily.other;
}

/// The plain id of a model, whichever provider it came through:
/// `us.anthropic.claude-opus-5-5-v1:0` (Bedrock), `claude-opus-4-5@20251101`
/// (Vertex) and `claude-opus-5-5[1m]` all lose their trimmings.
String modelId(String model) {
  final m = RegExp(r'(?:^|[./])(claude-[a-z0-9-]+)').firstMatch(model);
  if (m == null) return model;
  return m[1]!
      .replaceFirst(RegExp(r'-v\d+$'), '')
      .replaceFirst(RegExp(r'-\d{8}$'), '');
}

/// `claude-opus-5-5` → `Opus 5.5`. Unfamiliar ids are shown as they are.
String modelName(String model) {
  String name(String word, String version) =>
      '${word[0].toUpperCase()}${word.substring(1)} '
      '${version.replaceAll('-', '.')}';
  final id = modelId(model);
  final m = RegExp(r'^claude-([a-z]+)-(\d+(?:-\d{1,2})?)$').firstMatch(id);
  if (m != null) return name(m[1]!, m[2]!);
  // Up to 3.7 the version came first.
  final old = RegExp(r'^claude-(\d+(?:-\d)?)-([a-z]+)$').firstMatch(id);
  return old == null ? id : name(old[2]!, old[1]!);
}
