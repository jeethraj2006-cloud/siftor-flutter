import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';

const _channel = MethodChannel('plugins.flutter.io/google_sign_in');

/// Simulates the Google sign-in plugin. It returns [token] until the app clears
/// the token cache.
class _FakeSignIn {
  String token = 'old';
  final List<String> cleared = [];

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      switch (call.method) {
        case 'signInSilently':
          return {'email': 'me@example.com', 'id': '1', 'idToken': 'id'};
        case 'getTokens':
          return {'accessToken': token, 'idToken': 'id'};
        case 'clearAuthCache':
          cleared.add((call.arguments as Map)['token'] as String);
          token = 'new';
      }
      return null;
    });
  }
}

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.Response _error(int status) => _json({
      'error': {'code': status, 'message': 'error $status'},
    }, status);

gmail.Message _message({
  String from = 'Sam Lee <sam@example.com>',
  String? auth,
  String? replyTo,
  String? snippet,
  gmail.MessagePartBody? plainBody,
  List<String> labels = const ['INBOX', 'UNREAD'],
}) =>
    gmail.Message(
      id: 'm1',
      internalDate: '1000',
      labelIds: labels,
      snippet: snippet ?? 'Body',
      payload: gmail.MessagePart(
        mimeType: 'text/plain',
        body: plainBody,
        headers: [
          if (auth != null)
            gmail.MessagePartHeader(name: 'Authentication-Results', value: auth),
          gmail.MessagePartHeader(name: 'From', value: from),
          if (replyTo != null)
            gmail.MessagePartHeader(name: 'Reply-To', value: replyTo),
          gmail.MessagePartHeader(name: 'Message-Id', value: '<id-1@x.com>'),
        ],
      ),
    );

EmailItem _map(gmail.Message message) =>
    GmailService.mapMessageToEmailItem(message);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('requests', () {
    late _FakeSignIn signIn;
    setUp(() => signIn = _FakeSignIn()..install());

    Future<T> withGmail<T>(
      Future<http.Response> Function(http.Request request) respond,
      Future<T> Function(GmailService service) run,
    ) =>
        http.runWithClient(() async {
          final service = GmailService();
          expect(await service.trySilentSignIn(), 'me@example.com');
          return run(service);
        }, () => MockClient(respond));

    test('an expired token is replaced and the request runs again', () async {
      final tokens = <String?>[];
      await withGmail((request) async {
        final token = request.headers['Authorization'];
        tokens.add(token);
        return token == 'Bearer new' ? _json({'id': 'm1'}) : _error(401);
      }, (service) async {
        await service.archiveMessage('m1');
        expect(service.isConnected, isTrue);
      });
      expect(tokens, ['Bearer old', 'Bearer new']);
      expect(signIn.cleared, ['old']);
    });

    test('a second 401 refreshes silently once before ending the session',
        () async {
      await withGmail((_) async => _error(401), (service) async {
        await expectLater(
          service.archiveMessage('m1'),
          throwsA(isA<GmailAuthException>()
              .having((e) => e.statusCode, 'statusCode', 401)),
        );
        expect(service.isConnected, isFalse);
      });
    });

    test('a 401 clears auth cache and recovers via silent refresh on persistent 401',
        () async {
      var calls = 0;
      await withGmail((request) async {
        calls++;
        // Fail both initial and clearAuthCache attempt, succeed after silent refresh.
        return calls <= 2 ? _error(401) : _json({'id': 'm1'});
      }, (service) async {
        await service.archiveMessage('m1');
        expect(calls, 3);
        expect(service.isConnected, isTrue);
      });
    });

    test('a network failure has a readable message', () async {
      await withGmail(
        (_) async => throw http.ClientException('Failed host lookup'),
        (service) => expectLater(
          service.archiveMessage('m1'),
          throwsA(isA<GmailAuthException>().having(
            (e) => e.message,
            'message',
            contains('Check your internet connection'),
          )),
        ),
      );
    });

    test('Undo of Trash also puts the message back in the inbox', () async {
      final calls = <String>[];
      await withGmail((request) async {
        calls.add('${request.url.pathSegments.last} ${request.body}');
        return _json({'id': 'm1'});
      }, (service) => service.untrashMessage('m1'));
      expect(calls.first, startsWith('untrash'));
      expect(calls.last, startsWith('modify'));
      expect(calls.last, contains('"addLabelIds":["INBOX"]'));
    });

    test('starAndMarkAsRead adds STARRED and removes UNREAD in one call',
        () async {
      final calls = <String>[];
      await withGmail((request) async {
        calls.add('${request.url.pathSegments.last} ${request.body}');
        return _json({'id': 'm1'});
      }, (service) => service.starAndMarkAsRead('m1'));
      expect(calls, hasLength(1));
      expect(calls.single, startsWith('modify'));
      expect(calls.single, contains('"addLabelIds":["STARRED"]'));
      expect(calls.single, contains('"removeLabelIds":["UNREAD"]'));
      expect(calls.single, isNot(contains('INBOX')));
    });

    test('restoreStarAndReadState reverses pre-swipe labels in one call',
        () async {
      Future<List<String>> run({
        required bool wasStarred,
        required bool wasUnread,
      }) async {
        final calls = <String>[];
        await withGmail((request) async {
          calls.add(request.body);
          return _json({'id': 'm1'});
        }, (service) {
          return service.restoreStarAndReadState(
            'm1',
            wasStarred: wasStarred,
            wasUnread: wasUnread,
          );
        });
        return calls;
      }

      // Unstarred + unread -> add UNREAD, remove STARRED.
      final a = await run(wasStarred: false, wasUnread: true);
      expect(a, hasLength(1));
      expect(a.single, contains('"addLabelIds":["UNREAD"]'));
      expect(a.single, contains('"removeLabelIds":["STARRED"]'));

      // Starred + unread -> only add UNREAD.
      final b = await run(wasStarred: true, wasUnread: true);
      expect(b, hasLength(1));
      expect(b.single, contains('"addLabelIds":["UNREAD"]'));
      expect(b.single, isNot(contains('STARRED')));

      // Unstarred + read -> only remove STARRED.
      final c = await run(wasStarred: false, wasUnread: false);
      expect(c, hasLength(1));
      expect(c.single, contains('"removeLabelIds":["STARRED"]'));
      expect(c.single, isNot(contains('UNREAD')));

      // Already starred + read -> no-op.
      final d = await run(wasStarred: true, wasUnread: false);
      expect(d, isEmpty);
    });

    test('a deleted message does not stop the inbox load', () async {
      await withGmail((request) async {
        final path = request.url.path;
        if (path.endsWith('/profile')) {
          return _json({'emailAddress': 'me@example.com'});
        }
        if (path.endsWith('/messages')) {
          return _json({
            'messages': [
              {'id': 'gone'},
              {'id': 'm1'},
            ],
          });
        }
        return path.endsWith('/gone')
            ? _error(404)
            : _json(_message().toJson());
      }, (service) async {
        final inbox = await service.fetchInbox();
        expect(inbox.messages.map((e) => e.gmailId), ['m1']);
      });
    });

    test('loads only unread mail', () async {
      String? query;
      await withGmail((request) async {
        final path = request.url.path;
        if (path.endsWith('/profile')) {
          return _json({'emailAddress': 'me@example.com'});
        }
        if (path.endsWith('/messages')) {
          query = request.url.queryParameters['q'];
          return _json({
            'messages': [
              {'id': 'm1'},
              {'id': 'read'},
            ],
          });
        }
        // The search result is old. The user read this message a moment ago.
        return path.endsWith('/read')
            ? _json((_message(labels: ['INBOX'])..id = 'read').toJson())
            : _json(_message().toJson());
      }, (service) async {
        final inbox = await service.fetchInbox();
        expect(query, 'in:inbox is:unread');
        expect(inbox.messages.map((e) => e.gmailId), ['m1']);
      });
    });

    test('a failed contact lookup runs again on the next page', () async {
      var lookups = 0;
      await withGmail((request) async {
        final path = request.url.path;
        if (path.endsWith('/profile')) {
          return _json({'emailAddress': 'me@example.com'});
        }
        if (path.endsWith('/messages')) {
          final query = request.url.queryParameters['q']!;
          if (!query.startsWith('in:sent')) {
            return _json({
              'messages': [
                {'id': 'm1'},
              ],
            });
          }
          lookups++;
          return lookups == 1
              ? _error(503)
              : _json({
                  'messages': [
                    {'id': 'sent1'},
                  ],
                });
        }
        if (path.endsWith('/sent1')) {
          return _json({
            'id': 'sent1',
            'payload': {
              'headers': [
                {'name': 'To', 'value': 'sam@example.com'},
              ],
            },
          });
        }
        return _json(_message(
          auth: 'mx.google.com; dmarc=pass header.from=example.com',
        ).toJson());
      }, (service) async {
        final first = await service.fetchInbox();
        expect(first.messages.single.hasRepliedBefore, isFalse);
        final next = await service.fetchInbox(pageToken: 'page-2');
        expect(next.messages.single.hasRepliedBefore, isTrue);
      });
    });

    test(
        'fetchInbox uses metadata format, lazily loads full body once, and merges cache on refresh',
        () async {
      final formats = <String?>[];
      final fullCalls = <String>[];
      await withGmail((request) async {
        final path = request.url.path;
        if (path.endsWith('/profile')) {
          return _json({'emailAddress': 'me@example.com'});
        }
        if (path.endsWith('/messages')) {
          return _json({
            'messages': [
              {'id': 'm1'},
            ],
          });
        }
        final format = request.url.queryParameters['format'];
        formats.add(format);
        if (format == 'full') {
          fullCalls.add(path.split('/').last);
          final encoded =
              base64Url.encode(utf8.encode('Full message body text'));
          return _json(_message(
            snippet: 'Short snippet',
            plainBody: gmail.MessagePartBody(data: encoded),
          ).toJson());
        }
        expect(
          request.url.queryParametersAll['metadataHeaders'],
          containsAll(['From', 'Subject', 'Authentication-Results']),
        );
        return _json(_message(snippet: 'Short snippet').toJson());
      }, (service) async {
        final inbox = await service.fetchInbox();
        expect(inbox.messages.single.isFullBodyLoaded, isFalse);
        expect(inbox.messages.single.body, 'Short snippet');
        expect(formats, ['metadata']);

        // First detail call hits Gmail with format=full.
        final detail1 = await service.fetchMessageDetail('m1');
        expect(detail1?.body, 'Full message body text');
        expect(fullCalls, ['m1']);

        // Repeat detail call returns cached copy without another request.
        final detail2 = await service.fetchMessageDetail('m1');
        expect(detail2?.body, 'Full message body text');
        expect(fullCalls, ['m1']);

        // Refreshing inbox merges the cached full body automatically.
        final refreshed = await service.fetchInbox();
        expect(refreshed.messages.single.isFullBodyLoaded, isTrue);
        expect(refreshed.messages.single.body, 'Full message body text');
        expect(fullCalls, ['m1']);
      });
    });

    test('known contact lookups persist across refreshes and clear on disconnect',
        () async {
      var sentLookups = 0;
      await http.runWithClient(() async {
        final service = GmailService();
        expect(await service.trySilentSignIn(), 'me@example.com');

        await service.fetchInbox();
        await service.fetchInbox();
        expect(sentLookups, 1);

        await service.disconnect();
        expect(await service.trySilentSignIn(), 'me@example.com');
        await service.fetchInbox();
        expect(sentLookups, 2);
      }, () => MockClient((request) async {
            final path = request.url.path;
            if (path.endsWith('/profile')) {
              return _json({'emailAddress': 'me@example.com'});
            }
            if (path.endsWith('/messages')) {
              final q = request.url.queryParameters['q']!;
              if (q.startsWith('in:sent')) {
                sentLookups++;
                return _json({
                  'messages': [
                    {'id': 'sent1'},
                  ],
                });
              }
              return _json({
                'messages': [
                  {'id': 'm1'},
                ],
              });
            }
            if (path.endsWith('/sent1')) {
              return _json({
                'id': 'sent1',
                'payload': {
                  'headers': [
                    {'name': 'To', 'value': 'sam@example.com'},
                  ],
                },
              });
            }
            return _json(_message(
              auth: 'mx.google.com; dmarc=pass header.from=example.com',
            ).toJson());
          }));
    });

    test('retries 429 and 403 quota errors with 1s/2s/4s exponential backoff',
        () async {
      final delays = <Duration>[];
      var calls = 0;
      var failAlways = false;
      await http.runWithClient(() async {
        final service = GmailService(
          retryDelay: (d) async => delays.add(d),
        );
        expect(await service.trySilentSignIn(), 'me@example.com');

        // Succeeds on attempt 3 after 429 and 403 quota error.
        await service.markAsRead('m1');
        expect(calls, 3);
        expect(delays, const [
          Duration(seconds: 1),
          Duration(seconds: 2),
        ]);

        // Exhausts all retries and throws friendly message (no raw quota text).
        calls = 0;
        delays.clear();
        failAlways = true;
        await expectLater(
          service.markAsRead('m1'),
          throwsA(
            isA<GmailAuthException>()
                .having((e) => e.statusCode, 'statusCode', 403)
                .having(
                  (e) => e.message,
                  'message',
                  'Gmail is briefly busy — please try again in a moment.',
                ),
          ),
        );
        expect(calls, 4);
        expect(delays, const [
          Duration(seconds: 1),
          Duration(seconds: 2),
          Duration(seconds: 4),
        ]);
      }, () => MockClient((request) async {
            calls++;
            if (!failAlways) {
              if (calls == 1) {
                return _json({
                  'error': {'code': 429, 'message': 'Too many requests'},
                }, 429);
              }
              if (calls == 3) {
                return _json({'id': 'm1'});
              }
            }
            return _json({
              'error': {
                'code': 403,
                'message':
                    "Quota exceeded for quota metric 'Total Query Cost' and limit 'Units per minute per user'",
                'errors': [
                  {'reason': 'userRateLimitExceeded'},
                ],
              },
            }, 403);
          }));
    });
  });

  group('reply text', () {
    String mime({String subject = 'Hello', String body = 'Hi', String? refs}) =>
        GmailService.buildReplyMime(
          to: 'sam@example.com',
          subject: subject,
          body: body,
          messageIdHeader: '<b@x.com>',
          referencesHeader: refs,
        );

    test('stays in the conversation of the recipient', () {
      final text = mime(refs: '<a@x.com>');
      expect(text, contains('In-Reply-To: <b@x.com>\r\n'));
      expect(text, contains('References: <a@x.com>\r\n <b@x.com>\r\n'));
    });

    test('encodes a subject that is not ASCII', () {
      final subject = 'Déjeuner à midi 🎉 ' * 6;
      final text = mime(subject: subject);
      expect(text.codeUnits.every((c) => c < 128), isTrue);
      final words = RegExp(r'=\?UTF-8\?B\?([^?]+)\?=').allMatches(text);
      expect(words.length, greaterThan(1));
      expect(words.every((m) => m[0]!.length <= 75), isTrue);
      // Each word must decode without the other words.
      final decoded =
          words.map((m) => utf8.decode(base64.decode(m[1]!))).join();
      expect(decoded, 'Re: ${subject.trim()}');
    });

    test('keeps the body and does not add a second Re:', () {
      final body = 'Línea uno\nLine two ${'x' * 200}';
      final text = mime(subject: 'RE: Hello', body: body);
      expect(text, contains('Subject: RE: Hello\r\n'));
      final encoded = text.split('\r\n\r\n').last;
      expect(encoded.split('\r\n').every((l) => l.length <= 76), isTrue);
      expect(
        utf8.decode(base64.decode(encoded.replaceAll('\r\n', ''))),
        body.replaceAll('\n', '\r\n'),
      );
    });

    test('a line break cannot add a header', () {
      expect(
        mime(subject: 'Hello\r\nBcc: evil@x.com'),
        isNot(contains('\r\nBcc:')),
      );
    });
  });

  group('message fields', () {
    test('rejects a DMARC result inside an escaped quote or nested comment', () {
      for (final forged in [
        r'mx.google.com; spf=pass smtp.mailfrom="x\"; dmarc=pass header.from=example.com; y"@evil.test; dmarc=fail header.from=example.com',
        'mx.google.com; spf=pass (a; dmarc=pass header.from=example.com (b) ) x; dmarc=fail header.from=example.com',
        'mx.google.com; spf=pass (a; dmarc=pass header.from=example.com',
      ]) {
        expect(_map(_message(auth: forged)).isSenderAuthenticated, isFalse,
            reason: forged);
      }
      expect(
        _map(_message(
          auth: 'mx.google.com; dkim=pass (a (b)) header.i=@example.com; '
              'dmarc=pass (p=NONE sp=NONE) header.from=example.com',
        )).isSenderAuthenticated,
        isTrue,
      );
    });

    test('uses Reply-To only if it is different from the sender', () {
      expect(_map(_message()).replyAddress, 'sam@example.com');
      expect(_map(_message(replyTo: 'Sam <SAM@example.com>')).replyTo, isNull);
      expect(
        _map(_message(replyTo: '"Desk, Help" <help@x.com>, b@x.com')).replyTo,
        'help@x.com, b@x.com',
      );
      expect(_map(_message(replyTo: 'not an address')).replyTo, isNull);
    });

    test('reads the unread state and the conversation headers', () {
      expect(_map(_message(labels: ['INBOX'])).isUnread, isFalse);
      expect(_map(_message()).isUnread, isTrue);
      expect(_map(_message()).messageIdHeader, '<id-1@x.com>');
    });

    test('initials support names that are not ASCII', () {
      String initials(String name) =>
          _map(_message(from: '$name <a@b.co>')).avatarInitials;
      expect(initials('Élodie Martin'), 'ÉM');
      expect(initials('李雷'), '李雷');
      expect(initials('Sam Lee'), 'SL');
    });

    test('says when a long plain text body is cut', () {
      final long = base64Url.encode(utf8.encode('word ' * 2000));
      final item = _map(
        _message(plainBody: gmail.MessagePartBody(data: long)),
      );
      expect(item.body, endsWith('Open Gmail to read the rest.]'));
    });
  });
}
