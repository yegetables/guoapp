import 'dart:convert';

class StudyCheck {
  const StudyCheck({
    required this.question,
    required this.options,
    required this.answer,
    required this.explanation,
  });

  final String question;
  final List<String> options;
  final int answer;
  final String explanation;
}

class StudyLesson {
  const StudyLesson({
    required this.id,
    required this.title,
    required this.summary,
    required this.paragraphs,
    required this.check,
  });

  final String id;
  final String title;
  final String summary;
  final List<String> paragraphs;
  final StudyCheck check;

  int get minutes =>
      (paragraphs.fold(0, (total, text) => total + text.length) ~/ 220 + 1)
          .clamp(1, 999)
          .toInt();
}

class StudyCourse {
  const StudyCourse({
    required this.id,
    required this.subject,
    required this.title,
    required this.intro,
    required this.glyph,
    required this.color,
    required this.lessons,
  });

  final String id;
  final String subject;
  final String title;
  final String intro;
  final String glyph;
  final int color;
  final List<StudyLesson> lessons;
}

const studyCourses = [
  StudyCourse(
    id: 'english',
    subject: '英语听读',
    title: '把英语用在日常里',
    intro: '从校园场景出发，练习阅读、表达与信息提取。',
    glyph: 'Aa',
    color: 0xFF2D6A5B,
    lessons: [
      StudyLesson(
        id: 'english-library',
        title: '在图书馆借一本书',
        summary: '认识借阅场景中的常用表达。',
        paragraphs: [
          '先认识三个词：borrow 表示借入，return 表示归还，renew 表示续借。它们都可以作为动词使用。借书时，可以说：I\'d like to borrow this book.（我想借这本书。）',
          '阅读这段对话：\nStudent: How long can I keep it?\nLibrarian: You can keep it for two weeks.\nStudent: Can I renew it online?\nLibrarian: Yes, if no one else has reserved it.',
          '提取信息时，先找时间，再看条件。two weeks 表示两周；if 引出的条件是没有其他人预约。这段对话中的 online 表示在网上。试着用中文复述借阅期限和续借条件。',
        ],
        check: StudyCheck(
          question: '对话中的借阅期限是多久？',
          options: ['一天', '两周', '两个月'],
          answer: 1,
          explanation: 'You can keep it for two weeks. 表示可以借阅两周。',
        ),
      ),
      StudyLesson(
        id: 'english-directions',
        title: '问路时抓住方向词',
        summary: '用简单句说明路线，区分位置与动作。',
        paragraphs: [
          '问路时可使用 Excuse me, how can I get to the library?（打扰一下，去图书馆怎么走？）get to 表示到达某个地点。',
          'Go straight, then turn left at the second crossing. 意思是直走，然后在第二个路口左转。straight 表示向前直行；turn left 和 turn right 分别表示左转和右转。',
          '位置表达也很常用：next to 表示紧挨着，opposite 表示在对面，between A and B 表示在 A 与 B 之间。描述路线时，先说动作，再补充地标，会更容易理解。',
        ],
        check: StudyCheck(
          question: 'turn right 的意思是？',
          options: ['右转', '直走', '左转'],
          answer: 0,
          explanation: 'right 在这里表示右边，turn right 就是右转。',
        ),
      ),
    ],
  ),
  StudyCourse(
    id: 'math',
    subject: '数学基础',
    title: '理解极限的第一步',
    intro: '用直观例子理解变化、趋近与连续。',
    glyph: '∑',
    color: 0xFF426485,
    lessons: [
      StudyLesson(
        id: 'math-limit',
        title: '趋近，不等于取到',
        summary: '从一个简单函数认识极限。',
        paragraphs: [
          '考虑函数 f(x)=2x。当 x 依次取 0.9、0.99、0.999 时，函数值分别是 1.8、1.98、1.998。输入越来越靠近 1，输出也越来越靠近 2。',
          '如果从另一侧靠近，取 x=1.1、1.01、1.001，得到的函数值分别是 2.2、2.02、2.002。左右两侧都趋近同一个数 2，我们就说 x 趋近 1 时，2x 的极限是 2。',
          '讨论极限时，关注的是附近的变化趋势，而不是只看函数在那个点的取值。判断两侧极限是否一致，是理解函数极限的重要一步。可以把上面的数值列成两列，亲手观察它们离 2 还有多远。',
        ],
        check: StudyCheck(
          question: 'x 趋近 1 时，2x 的极限是？',
          options: ['0', '1', '2'],
          answer: 2,
          explanation: '无论从左侧还是右侧靠近 1，2x 都趋近 2。',
        ),
      ),
      StudyLesson(
        id: 'math-continuity',
        title: '一条不断开的曲线',
        summary: '把函数值与极限联系起来。',
        paragraphs: [
          '直观上，连续的曲线在考察点附近没有突然跳跃。更准确地说，要讨论函数在 a 点连续，需要函数在 a 有定义、x 趋近 a 时的极限存在，并且这个极限等于 f(a)。',
          '以 f(x)=x² 为例，x 趋近 2 时，x² 趋近 4，而 f(2)=4。这两个值一致，所以这个函数在 2 处连续。',
          '练习时可以依次问三个问题：这个点能代入吗？附近的函数值趋近哪个数？这个数是否等于该点的函数值？把三个问题分开检查，比仅凭图像判断更可靠。',
        ],
        check: StudyCheck(
          question: '判断在 a 点连续时，极限应当等于什么？',
          options: ['函数值 f(a)', '输入 a 的两倍', '任意常数'],
          answer: 0,
          explanation: '连续要求极限存在，且等于该点的函数值。',
        ),
      ),
    ],
  ),
  StudyCourse(
    id: 'network',
    subject: '计算机基础',
    title: '看懂一次网页请求',
    intro: '从网址到响应，认识常见的网络概念。',
    glyph: 'HTTP',
    color: 0xFFAB7045,
    lessons: [
      StudyLesson(
        id: 'network-request',
        title: '请求与响应',
        summary: '认识浏览器和服务器的基本分工。',
        paragraphs: [
          '浏览器访问一个网页时，会向服务器发出请求。服务器处理后返回响应。可以把它想成提问和回答：请求说明想获得什么，响应带回结果。',
          '网址通常包括协议、主机和路径。例如 https://example.com/guide 中，https 是协议，example.com 是主机名，/guide 是路径。路径用来指明服务器上的某个资源。',
          '请求方法描述要执行的动作。GET 常用于获取资源；POST 常用于提交数据。响应还会包含状态码，帮助客户端判断这次请求的结果。',
        ],
        check: StudyCheck(
          question: 'GET 方法通常用于什么？',
          options: ['获取资源', '关闭电脑', '调整屏幕亮度'],
          answer: 0,
          explanation: 'GET 通常用于请求获取服务器上的资源。',
        ),
      ),
      StudyLesson(
        id: 'network-status',
        title: '从状态码读懂结果',
        summary: '理解常见结果，区分成功、跳转与错误。',
        paragraphs: [
          'HTTP 状态码由三位数字组成。第一位数字表明结果的类别：2xx 表示成功，3xx 表示重定向，4xx 表示客户端错误，5xx 表示服务器错误。',
          '200 表示请求成功。301 表示资源被永久移到另一个位置。404 表示服务器没有找到所请求的资源。遇到 404，可以先检查网址或路径是否写对。',
          '状态码能够说明结果类别，但通常不能单独说明全部原因。排查问题时，还要结合请求的地址、方法以及服务器返回的具体内容。',
        ],
        check: StudyCheck(
          question: '404 通常表示什么？',
          options: ['请求成功', '资源未找到', '永久重定向'],
          answer: 1,
          explanation: '404 表示服务器没有找到请求所指向的资源。',
        ),
      ),
    ],
  ),
];

final studyLessons = [for (final course in studyCourses) ...course.lessons];

String studyDayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

class StudyRecord {
  const StudyRecord({
    this.nickname = '青禾同学',
    this.goalMinutes = 15,
    this.completed = const {},
    this.notes = const {},
    this.seconds = const {},
    this.lastLesson,
  });

  final String nickname;
  final int goalMinutes;
  final Set<String> completed;
  final Map<String, String> notes;
  final Map<String, int> seconds;
  final String? lastLesson;

  StudyRecord toggleComplete(String id) => copyWith(
    completed: completed.contains(id)
        ? ({...completed}..remove(id))
        : {...completed, id},
  );

  StudyRecord setNote(String id, String text) => copyWith(
    notes: text.trim().isEmpty
        ? ({...notes}..remove(id))
        : {...notes, id: text.length > 4000 ? text.substring(0, 4000) : text},
  );

  StudyRecord addSeconds(DateTime day, int amount) {
    if (amount <= 0) return this;
    final key = studyDayKey(day);
    final total = ((seconds[key] ?? 0) + amount).clamp(0, 86400).toInt();
    return copyWith(seconds: {...seconds, key: total});
  }

  int minutesOn(DateTime day) => (seconds[studyDayKey(day)] ?? 0) ~/ 60;

  double progressOf(StudyCourse course) =>
      course.lessons.where((lesson) => completed.contains(lesson.id)).length /
      course.lessons.length;

  int get completedLessons =>
      studyLessons.where((lesson) => completed.contains(lesson.id)).length;

  StudyRecord copyWith({
    String? nickname,
    int? goalMinutes,
    Set<String>? completed,
    Map<String, String>? notes,
    Map<String, int>? seconds,
    String? lastLesson,
  }) => StudyRecord(
    nickname: nickname ?? this.nickname,
    goalMinutes: goalMinutes ?? this.goalMinutes,
    completed: completed ?? this.completed,
    notes: notes ?? this.notes,
    seconds: seconds ?? this.seconds,
    lastLesson: lastLesson ?? this.lastLesson,
  );

  String encode() => jsonEncode({
    'version': 1,
    'nickname': nickname,
    'goal': goalMinutes,
    'completed': completed.toList(),
    'notes': notes,
    'seconds': seconds,
    'lastLesson': lastLesson,
  });

  static StudyRecord decode(String? text) {
    if (text == null || text.trim().isEmpty || text.length > 131072) {
      return const StudyRecord();
    }
    try {
      final json = jsonDecode(text);
      if (json is! Map) return const StudyRecord();
      final done = json['completed'];
      final rawNotes = json['notes'];
      final rawSeconds = json['seconds'];
      final nickname = '${json['nickname'] ?? ''}'.trim();
      return StudyRecord(
        nickname: nickname.isEmpty
            ? '青禾同学'
            : nickname.length > 24
            ? nickname.substring(0, 24)
            : nickname,
        goalMinutes: ((json['goal'] as num?)?.toInt() ?? 15)
            .clamp(5, 120)
            .toInt(),
        completed: {
          if (done is List)
            for (final id in done)
              if ('$id'.trim().isNotEmpty) '$id',
        },
        notes: {
          if (rawNotes is Map)
            for (final entry in rawNotes.entries)
              if (entry.value is String &&
                  (entry.value as String).trim().isNotEmpty)
                '${entry.key}': (entry.value as String).length > 4000
                    ? (entry.value as String).substring(0, 4000)
                    : entry.value as String,
        },
        seconds: {
          if (rawSeconds is Map)
            for (final entry in rawSeconds.entries)
              if (DateTime.tryParse('${entry.key}') != null &&
                  entry.value is num)
                '${entry.key}': (entry.value as num)
                    .toInt()
                    .clamp(0, 86400)
                    .toInt(),
        },
        lastLesson: switch (json['lastLesson']) {
          final String value when value.isNotEmpty && value != 'null' => value,
          _ => null,
        },
      );
    } catch (_) {
      return const StudyRecord();
    }
  }
}

class StudyGateState {
  const StudyGateState({
    this.graceMinutes = 5,
    this.failures = 0,
    this.retryAfter,
  });

  final int graceMinutes;
  final int failures;
  final DateTime? retryAfter;

  String encode() => jsonEncode({
    'version': 1,
    'grace': graceMinutes,
    'failures': failures,
    'retryAfter': retryAfter?.toUtc().toIso8601String(),
  });

  static StudyGateState decode(String? text) {
    if (text == null || text.trim().isEmpty || text.length > 8192) {
      return const StudyGateState();
    }
    try {
      final json = jsonDecode(text);
      if (json is! Map) return const StudyGateState();
      return StudyGateState(
        graceMinutes: ((json['grace'] as num?)?.toInt() ?? 5)
            .clamp(1, 120)
            .toInt(),
        failures: ((json['failures'] as num?)?.toInt() ?? 0)
            .clamp(0, 999)
            .toInt(),
        retryAfter: DateTime.tryParse('${json['retryAfter'] ?? ''}')?.toLocal(),
      );
    } catch (_) {
      return const StudyGateState();
    }
  }
}

StudyLesson suggestedLesson(StudyRecord record) {
  final last = studyLessons
      .where((lesson) => lesson.id == record.lastLesson)
      .firstOrNull;
  if (last != null && !record.completed.contains(last.id)) return last;
  final lastCourse = studyCourses
      .where(
        (course) =>
            course.lessons.any((lesson) => lesson.id == record.lastLesson),
      )
      .firstOrNull;
  return lastCourse?.lessons
          .where((lesson) => !record.completed.contains(lesson.id))
          .firstOrNull ??
      studyLessons
          .where((lesson) => !record.completed.contains(lesson.id))
          .firstOrNull ??
      last ??
      studyLessons.first;
}
