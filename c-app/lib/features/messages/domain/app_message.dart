import 'dart:convert';
import 'shared_job_card.dart';
import 'interview_invitation.dart';
import 'exam_invitation.dart';

enum AppMessageCategory { hr, system, company }

class ChatMessage {
  const ChatMessage({
    required this.messageId,
    required this.senderId,
    required this.content,
    required this.mine,
    required this.createdAt,
    this.type = 1,
    this.deliveryStatus,
    this.attachmentUrl,
  });
  final int messageId, senderId, type;
  final String? deliveryStatus;
  final String? attachmentUrl;
  final String content;
  final bool mine;
  final DateTime createdAt;
  SharedJobCard? get jobCard => SharedJobCard.parse(type, content);
  InterviewInvitation? get interviewInvitation =>
      type == 1 ? InterviewInvitation.parse(content) : null;
  ExamInvitation? get examInvitation =>
      type == 1 || type == 5 ? ExamInvitation.parse(content) : null;

  Map<String, dynamic>? get reschedule {
    if (type != 5) return null;
    try {
      final raw = jsonDecode(content);
      if (raw is! Map ||
          raw['kind'] != 'interview_reschedule' ||
          raw['version'] != 1) {
        return null;
      }
      return Map<String, dynamic>.from(raw);
    } catch (_) {
      return null;
    }
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    messageId: AppMessage._asInt(json['messageId']),
    senderId: AppMessage._asInt(json['senderId']),
    content: json['content']?.toString() ?? '',
    mine:
        (json['mine'] ?? json['isMine']) == true ||
        (json['mine'] ?? json['isMine'])?.toString() == '1',
    attachmentUrl: AppMessage._asNullableString(json['attachmentUrl']),
    type: int.tryParse('${json['type']}') ?? 1,
    deliveryStatus:
        ['read', 'delivered', 'received'].contains(json['deliveryStatus'])
        ? json['deliveryStatus'] as String
        : null,
    createdAt:
        DateTime.tryParse(
          ((json['createdAt'] ?? json['sendTime'])?.toString() ?? '')
              .replaceFirst(' ', 'T'),
        ) ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

class AppMessage {
  const AppMessage({
    required this.sourceId,
    required this.category,
    required this.title,
    required this.content,
    required this.occurredAt,
    required this.unreadCount,
    this.avatarUrl,
    this.targetUrl,
    this.badge,
    this.threadType,
    this.threadId,
    this.messageCount = 1,
  });

  final int sourceId;
  final AppMessageCategory category;
  final String title;
  final String content;
  final DateTime occurredAt;
  final int unreadCount;
  final String? avatarUrl;
  final String? targetUrl;
  final String? badge;
  final String? threadType;
  final int? threadId;
  final int messageCount;

  int? get companyId {
    if (category != AppMessageCategory.company || targetUrl == null) {
      return null;
    }
    final uri = Uri.tryParse(targetUrl!);
    if (uri == null ||
        uri.hasScheme ||
        uri.hasAuthority ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 'companies') {
      return null;
    }
    final id = int.tryParse(uri.pathSegments[1]);
    return id != null && id > 0 ? id : null;
  }

  factory AppMessage.fromJson(Map<String, dynamic> json) {
    return AppMessage(
      sourceId: _asInt(json['sourceId']),
      category: switch (json['category']?.toString().toUpperCase()) {
        'HR' => AppMessageCategory.hr,
        'COMPANY' => AppMessageCategory.company,
        _ => AppMessageCategory.system,
      },
      title: json['title']?.toString() ?? '消息',
      content: json['content']?.toString() ?? '',
      occurredAt:
          DateTime.tryParse(
            (json['occurredAt']?.toString() ?? '').replaceFirst(' ', 'T'),
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      unreadCount: _asInt(json['unreadCount']),
      avatarUrl: _asNullableString(json['avatarUrl']),
      targetUrl: _asNullableString(json['targetUrl']),
      badge: _asNullableString(json['badge']),
      threadType: _asNullableString(json['threadType']),
      threadId: int.tryParse('${json['threadId']}'),
      messageCount: int.tryParse('${json['messageCount']}') ?? 1,
    );
  }

  AppMessage copyWith({int? unreadCount}) {
    return AppMessage(
      sourceId: sourceId,
      category: category,
      title: title,
      content: content,
      occurredAt: occurredAt,
      unreadCount: unreadCount ?? this.unreadCount,
      avatarUrl: avatarUrl,
      targetUrl: targetUrl,
      badge: badge,
      threadType: threadType,
      threadId: threadId,
      messageCount: messageCount,
    );
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String? _asNullableString(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}
