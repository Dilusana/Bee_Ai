import '../models/chat_message.dart';
import '../models/flashcard.dart';
import '../models/reminder_item.dart';

abstract final class SeedData {
  static const String studyReminderId = 'rem_python_study';
  static const String billReminderId = 'rem_electricity_bill';

  static List<ReminderItem> initialReminders({DateTime? now}) {
    final base = now ?? DateTime.now();
    var studyTime = DateTime(base.year, base.month, base.day, 20, 0);
    if (studyTime.isBefore(base)) {
      studyTime = DateTime(base.year, base.month, base.day, 20, 0);
    }
    final billTime = DateTime(base.year, base.month, base.day + 1, 10, 0);

    return [
      ReminderItem(
        id: studyReminderId,
        notificationId: 101,
        title: 'Python Study Session',
        scheduledAt: studyTime,
        notes: 'Topics: Decorators & Generators · 12 Flashcards ready',
        category: ReminderCategory.study,
      ),
      ReminderItem(
        id: billReminderId,
        notificationId: 102,
        title: 'Electricity Bill Payment',
        scheduledAt: billTime,
        notes: 'Queued for tomorrow auto-reminder',
        category: ReminderCategory.bill,
        amountLabel: '\$74.50',
      ),
    ];
  }

  static List<ChatMessage> initialMessages() {
    return const [
      ChatMessage(
        id: 'msg_user_initial',
        sender: MessageSender.user,
        text: 'What reminders do I have scheduled for this evening?',
        timestampLabel: '18:42',
      ),
      ChatMessage(
        id: 'msg_companion_initial',
        sender: MessageSender.companion,
        text:
            'You have a Python Study Session at 8:00 PM and your electricity bill payment (\$74.50) is queued for tomorrow. Would you like me to prepare your study flashcards?',
        timestampLabel: '18:42',
        highlights: ['Python Study Session', '\$74.50'],
        flashcardAction: FlashcardActionPayload(
          title: 'Drafted 12 Flashcards',
          subtitle: 'Topics: Decorators & Generators',
          reminderId: studyReminderId,
          snoozeMinutes: 15,
        ),
      ),
    ];
  }

  static List<StudyFlashcard> pythonFlashcards() {
    return const [
      StudyFlashcard(
        id: 'fc_1',
        topic: 'Decorators',
        question: 'What is a Python decorator at its core?',
        answer:
            'A callable that takes a function (or class) as an argument and returns a new or modified function, enabling reusable cross-cutting behavior without changing the original body.',
        codeSnippet: '@my_decorator\ndef greet():\n    return "Hello"',
      ),
      StudyFlashcard(
        id: 'fc_2',
        topic: 'Decorators',
        question: 'Why should you apply @functools.wraps(func) inside a decorator?',
        answer:
            'It preserves the original function\'s metadata such as __name__, __doc__, and __annotations__ on the wrapper function for debugging and introspection.',
        codeSnippet: 'from functools import wraps\n\ndef log(fn):\n    @wraps(fn)\n    def wrapper(*args, **kwargs):\n        return fn(*args, **kwargs)\n    return wrapper',
      ),
      StudyFlashcard(
        id: 'fc_3',
        topic: 'Decorators',
        question: 'How do you write a decorator that accepts its own parameters?',
        answer:
            'Add an outer factory function that accepts the decorator arguments and returns the actual decorator function, which in turn returns the wrapper.',
        codeSnippet: 'def repeat(n):\n    def decorator(fn):\n        def wrapper(*a, **kw):\n            return [fn(*a, **kw) for _ in range(n)]\n        return wrapper\n    return decorator',
      ),
      StudyFlashcard(
        id: 'fc_4',
        topic: 'Decorators',
        question: 'In what order are stacked decorators applied?',
        answer:
            'Bottom-up at definition time: the decorator closest to def wraps the function first, and the topmost decorator runs outermost when the function is called.',
        codeSnippet: '@outer\n@inner\ndef work(): pass\n# Equivalent to: work = outer(inner(work))',
      ),
      StudyFlashcard(
        id: 'fc_5',
        topic: 'Decorators',
        question: 'How can a class act as a decorator in Python?',
        answer:
            'By storing the wrapped function in __init__ and implementing __call__(*args, **kwargs) so instances of the class can be invoked like functions.',
        codeSnippet: 'class Counter:\n    def __init__(self, fn):\n        self.fn = fn\n        self.calls = 0\n    def __call__(self, *a, **kw):\n        self.calls += 1\n        return self.fn(*a, **kw)',
      ),
      StudyFlashcard(
        id: 'fc_6',
        topic: 'Decorators',
        question: 'What is a common real-world use of @functools.lru_cache?',
        answer:
            'Memoizing expensive pure functions (like dynamic programming or repeated lookups) by caching return values keyed on their hashable arguments.',
        codeSnippet: 'from functools import lru_cache\n\n@lru_cache(maxsize=128)\ndef fib(n):\n    return n if n < 2 else fib(n-1) + fib(n-2)',
      ),
      StudyFlashcard(
        id: 'fc_7',
        topic: 'Generators',
        question: 'What makes a Python function a generator function?',
        answer:
            'Using the yield keyword inside the function body. Calling it returns a lazy generator iterator instead of executing the body immediately.',
        codeSnippet: 'def count_up(limit):\n    n = 1\n    while n <= limit:\n        yield n\n        n += 1',
      ),
      StudyFlashcard(
        id: 'fc_8',
        topic: 'Generators',
        question: 'Why are generators more memory-efficient than lists?',
        answer:
            'Generators produce one item on demand (O(1) memory) and suspend execution state between yields, rather than materializing every element in RAM at once.',
      ),
      StudyFlashcard(
        id: 'fc_9',
        topic: 'Generators',
        question: 'What is the difference between a list comprehension and a generator expression?',
        answer:
            'List comprehensions use brackets [...] and build the full list eagerly; generator expressions use parentheses (...) and evaluate lazily on iteration.',
        codeSnippet: 'squares_list = [x * x for x in range(1000)]\nsquares_gen = (x * x for x in range(1000))',
      ),
      StudyFlashcard(
        id: 'fc_10',
        topic: 'Generators',
        question: 'What exception signals that a generator has no more items?',
        answer:
            'StopIteration is raised automatically when the generator function returns or reaches the end of its body; for-loops catch it cleanly.',
      ),
      StudyFlashcard(
        id: 'fc_11',
        topic: 'Generators',
        question: 'What does `yield from iterable` do?',
        answer:
            'It delegates part of a generator\'s operations to another iterable or sub-generator, forwarding yielded values, send() values, and exceptions seamlessly.',
        codeSnippet: 'def flatten(nested):\n    for group in nested:\n        yield from group',
      ),
      StudyFlashcard(
        id: 'fc_12',
        topic: 'Generators',
        question: 'How does generator.send(value) work?',
        answer:
            'It resumes the paused generator and supplies `value` as the result of the current yield expression, enabling coroutine-style two-way communication.',
        codeSnippet: 'def accumulator():\n    total = 0\n    while True:\n        x = yield total\n        if x is not None:\n            total += x',
      ),
    ];
  }
}
