import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/models/dropbox_folder_access.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/dropbox_access_request_service.dart';
import 'package:promoter_admin/src/services/dropbox_api.dart';

void main() {
  group('DropboxCollaboratorRef.parse', () {
    test('prefers Dropbox account IDs and adds the dbid prefix', () {
      final withPrefix = DropboxCollaboratorRef.parse(
        ' dbid:AAH4f99T0taONIb-OurWxbNQ6ywGRopQngc ',
      );
      expect(withPrefix.usesAccountId, isTrue);
      expect(withPrefix.dropboxId, 'dbid:AAH4f99T0taONIb-OurWxbNQ6ywGRopQngc');
      expect(withPrefix.memberSelector, {
        '.tag': 'dropbox_id',
        'dropbox_id': 'dbid:AAH4f99T0taONIb-OurWxbNQ6ywGRopQngc',
      });

      final bare = DropboxCollaboratorRef.parse('AAH4f99T0taONIb');
      expect(bare.dropboxId, 'dbid:AAH4f99T0taONIb');
    });

    test('still accepts an email as a fallback invite target', () {
      final email = DropboxCollaboratorRef.parse('editor@example.com');
      expect(email.usesAccountId, isFalse);
      expect(email.memberSelector, {
        '.tag': 'email',
        'email': 'editor@example.com',
      });
    });

    test('rejects an empty collaborator', () {
      expect(
        () => DropboxCollaboratorRef.parse('  '),
        throwsArgumentError,
      );
    });
  });

  group('canRequestDropboxWriteAccess', () {
    test('is true after festival import with no write access', () {
      const workspace = FestivalWorkspace(
        festivalName: '70K',
        testingPointerUrl: 'https://www.dropbox.com/s/testing/pointer.txt',
        canEditBands: false,
        canEditSchedule: false,
        canEditDescriptions: false,
      );
      expect(workspace.canRequestDropboxWriteAccess, isTrue);
      expect(workspace.canOpenDropboxAccessRequest, isTrue);
    });

    test('is false when any write access is present or setup is incomplete', () {
      const withWrite = FestivalWorkspace(
        festivalName: '70K',
        testingPointerUrl: 'https://www.dropbox.com/s/testing/pointer.txt',
        canEditBands: true,
        canEditSchedule: false,
        canEditDescriptions: false,
      );
      expect(withWrite.canRequestDropboxWriteAccess, isFalse);
      expect(withWrite.canOpenDropboxAccessRequest, isTrue);

      const incomplete = FestivalWorkspace(
        festivalName: '70K',
        canEditBands: false,
        canEditSchedule: false,
        canEditDescriptions: false,
      );
      expect(incomplete.canRequestDropboxWriteAccess, isFalse);
      expect(incomplete.canOpenDropboxAccessRequest, isFalse);
    });
  });

  test('access request message uses the Dropbox account ID', () {
    expect(
      dropboxAccessRequestMessage(
        accountId: 'dbid:helper123',
        accountLabel: 'helper@example.com',
        festivalName: '70K',
      ),
      'Please grant Dropbox write access for 70K to helper@example.com.\n'
      'Dropbox account ID: dbid:helper123\n\n'
      'You can invite this account in Dropbox, or in Open Metal Fest Admin '
      'under Settings → Folder access.',
    );
  });

  test('request recipients prefer the imported setup contact email', () {
    expect(
      ownerEmailsFromMembers(const [
        DropboxFolderMember(
          email: 'owner@example.com',
          displayName: 'Owner',
          dropboxId: 'dbid:owner',
          accessLevel: 'owner',
          isOwner: true,
        ),
        DropboxFolderMember(
          email: 'editor@example.com',
          displayName: 'Editor',
          dropboxId: 'dbid:editor',
          accessLevel: 'editor',
        ),
      ]),
      ['owner@example.com'],
    );
    expect(
      resolveAccessRequestRecipients(
        dropboxOwnerEmails: const ['owner@example.com'],
        contactEmail: 'setup@example.com',
      ),
      ['setup@example.com'],
    );
    expect(
      resolveAccessRequestRecipients(
        dropboxOwnerEmails: const ['owner@example.com'],
        contactEmail: '',
      ),
      ['owner@example.com'],
    );
  });

  test('mailto URI includes owner, subject, and account ID body', () {
    final uri = dropboxAccessRequestMailtoUri(
      recipients: const ['owner@example.com'],
      subject: dropboxAccessRequestSubject('70K'),
      body: dropboxAccessRequestMessage(
        accountId: 'dbid:helper123',
        accountLabel: 'helper@example.com',
        festivalName: '70K',
      ),
    );
    expect(uri.scheme, 'mailto');
    expect(uri.path, 'owner@example.com');
    expect(uri.query, contains('subject=Dropbox%20write%20access%20request%20for%2070K'));
    expect(uri.query, contains('dbid%3Ahelper123'));
    expect(uri.query, isNot(contains('+')));
    expect(
      Uri.decodeComponent(uri.queryParameters['subject']!),
      'Dropbox write access request for 70K',
    );
    expect(Uri.decodeComponent(uri.query.split('body=').last), contains('dbid:helper123'));
  });

  test('parses pending invitees identified by Dropbox account ID', () {
    final members = parseSharedFolderMembersResponse({
      'users': [],
      'groups': [],
      'invitees': [
        {
          'access_type': {'.tag': 'editor'},
          'invitee': {'.tag': 'dropbox_id', 'dropbox_id': 'dbid:pending123'},
        },
      ],
    });

    expect(members, hasLength(1));
    expect(members.single.dropboxId, 'dbid:pending123');
    expect(members.single.isPendingInvite, isTrue);
  });
}
