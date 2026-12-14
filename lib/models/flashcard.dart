class StudyFlashcard {
  const StudyFlashcard({
    required this.id,
    required this.topic,
    required this.question,
    required this.answer,
    this.codeSnippet,
    this.isReviewed = false,
  });

  final String id;
  final String topic;
  final String question;
  final String answer;
  final String? codeSnippet;
  final bool isReviewed;

  StudyFlashcard copyWith({
    String? id,
    String? topic,
    String? question,
    String? answer,
    String? codeSnippet,
    bool? isReviewed,
  }) {
    return StudyFlashcard(
      id: id ?? this.id,
      topic: topic ?? this.topic,
      question: question ?? this.question,
      answer: answer ?? this.answer,
      codeSnippet: codeSnippet ?? this.codeSnippet,
      isReviewed: isReviewed ?? this.isReviewed,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'topic': topic,
      'question': question,
      'answer': answer,
      'codeSnippet': codeSnippet,
      'isReviewed': isReviewed,
    };
  }

  factory StudyFlashcard.fromJson(Map<String, dynamic> json) {
    return StudyFlashcard(
      id: json['id'] as String,
      topic: json['topic'] as String,
      question: json['question'] as String,
      answer: json['answer'] as String,
      codeSnippet: json['codeSnippet'] as String?,
      isReviewed: json['isReviewed'] as bool? ?? false,
    );
  }
}
