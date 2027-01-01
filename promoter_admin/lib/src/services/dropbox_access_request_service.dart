import 'package:promoter_admin/src/models/dropbox_folder_access.dart';
import 'package:promoter_admin/src/models/festival_workspace.dart';
import 'package:promoter_admin/src/services/dropbox_folder_access_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// Owner emails from Dropbox folder membership, ignoring pending invites.
List<String> ownerEmailsFromMembers(Iterable<DropboxFolderMember> members) {
  final emails = <String>{};
  for (final member in members) {
    if (!member.isOwner) continue;
    final email = member.email.trim();
    if (email.contains('@')) emails.add(email);
  }
  return emails.toList();
}

/// Prefer the exporter email stored in the imported setup file.
/// Fall back to Dropbox owner emails for older setups that lack that field.
List<String> resolveAccessRequestRecipients({
  required Iterable<String> dropboxOwnerEmails,
  String contactEmail = '',
}) {
  final contact = contactEmail.trim();
  if (contact.contains('@')) return [contact];
  final owners = <String>{};
  for (final raw in dropboxOwnerEmails) {
    final email = raw.trim();
    if (email.contains('@')) owners.add(email);
  }
  return owners.toList();
}

String dropboxAccessRequestSubject(String festivalName) {
  final name = festivalName.trim();
  if (name.isEmpty) return 'Dropbox write access request';
  return 'Dropbox write access request for $name';
}

/// Ready-to-send access request that identifies the connected Dropbox account
/// by ID (email is not unique enough).
String dropboxAccessRequestMessage({
  required String accountId,
  String accountLabel = '',
  String festivalName = '',
}) {
  final who = accountLabel.trim().isEmpty
      ? 'this Dropbox account'
      : accountLabel.trim();
  final festival = festivalName.trim().isEmpty
      ? 'this festival'
      : festivalName.trim();
  return 'Please grant Dropbox write access for $festival to $who.\n'
      'Dropbox account ID: $accountId\n\n'
      'You can invite this account in Dropbox, or in Open Metal Fest Admin '
      'under Settings → Folder access.';
}

/// Mailto clients expect RFC 3986 encoding (`%20` for spaces). Dart's
/// [Uri.queryParameters] uses form encoding, which writes `+` instead.
Uri dropboxAccessRequestMailtoUri({
  required List<String> recipients,
  required String subject,
  required String body,
}) {
  final query = [
    'subject=${Uri.encodeComponent(subject)}',
    'body=${Uri.encodeComponent(body)}',
  ].join('&');
  return Uri.parse('mailto:${recipients.join(',')}?$query');
}

/// Find who should receive a write-access request, then open a prefilled email.
class DropboxAccessRequestService {
  DropboxAccessRequestService(this.folderAccess);

  final DropboxFolderAccessService folderAccess;

  Future<List<String>> ownerEmailsFor(FestivalWorkspace workspace) async {
    final contact = workspace.accessContactEmail.trim();
    if (contact.contains('@')) return [contact];

    final found = <String>{};
    for (final kind in FestivalAccessFolderKind.values) {
      try {
        final members = await folderAccess.listMembers(
          workspace: workspace,
          kind: kind,
        );
        found.addAll(ownerEmailsFromMembers(members));
      } catch (_) {
        // Helpers with only share-link view access often cannot list members.
      }
    }
    return resolveAccessRequestRecipients(
      dropboxOwnerEmails: found,
      contactEmail: contact,
    );
  }

  Future<bool> openRequestEmail({
    required List<String> recipients,
    required String accountId,
    String accountLabel = '',
    String festivalName = '',
  }) async {
    if (recipients.isEmpty || accountId.trim().isEmpty) return false;
    final uri = dropboxAccessRequestMailtoUri(
      recipients: recipients,
      subject: dropboxAccessRequestSubject(festivalName),
      body: dropboxAccessRequestMessage(
        accountId: accountId,
        accountLabel: accountLabel,
        festivalName: festivalName,
      ),
    );
    return launchUrl(uri);
  }
}
