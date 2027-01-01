/// Who to invite on a shared folder. Dropbox account IDs uniquely identify
/// an account; email is kept only as a fallback for older invites.
class DropboxCollaboratorRef {
  const DropboxCollaboratorRef._({
    required this.email,
    required this.dropboxId,
  });

  factory DropboxCollaboratorRef.email(String email) =>
      DropboxCollaboratorRef._(email: email.trim(), dropboxId: '');

  factory DropboxCollaboratorRef.dropboxId(String dropboxId) =>
      DropboxCollaboratorRef._(email: '', dropboxId: dropboxId.trim());

  final String email;
  final String dropboxId;

  bool get usesAccountId => dropboxId.isNotEmpty;

  String get displayLabel => usesAccountId ? dropboxId : email;

  Map<String, String> get memberSelector {
    if (usesAccountId) {
      return {'.tag': 'dropbox_id', 'dropbox_id': dropboxId};
    }
    return {'.tag': 'email', 'email': email};
  }

  /// Parse a pasted collaborator. Account IDs are preferred; a value with `@`
  /// is treated as email. Bare IDs get the `dbid:` prefix Dropbox expects.
  static DropboxCollaboratorRef parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Dropbox account ID is required.');
    }
    if (trimmed.contains('@')) {
      return DropboxCollaboratorRef.email(trimmed);
    }
    final id = trimmed.toLowerCase().startsWith('dbid:')
        ? trimmed
        : 'dbid:$trimmed';
    return DropboxCollaboratorRef.dropboxId(id);
  }
}

/// Dropbox shared-folder member (for folder-level access control UI).
class DropboxFolderMember {
  const DropboxFolderMember({
    required this.email,
    required this.displayName,
    required this.dropboxId,
    required this.accessLevel,
    this.isOwner = false,
    this.isPendingInvite = false,
  });

  final String email;
  final String displayName;
  final String dropboxId;
  final String accessLevel;
  final bool isOwner;

  /// True when Dropbox listed this person under `invitees` (invite sent, not
  /// accepted yet). False for accepted `users` and groups.
  final bool isPendingInvite;

  /// Short status for Settings member lists.
  String get accessStatusLabel {
    if (isOwner) return 'Owner';
    if (isPendingInvite) return 'Invite pending';
    if (accessLevel.isEmpty) return 'Member';
    // Dropbox tags are lowercase (editor, viewer); title-case for display.
    return '${accessLevel[0].toUpperCase()}${accessLevel.substring(1)}';
  }
}

/// Resolved sharing metadata for a Dropbox folder path.
class DropboxFolderAccessInfo {
  const DropboxFolderAccessInfo({
    required this.apiPath,
    required this.sharedFolderId,
    required this.isOwner,
  });

  final String apiPath;
  final String sharedFolderId;
  final bool isOwner;

  bool get canManageMembers => isOwner && sharedFolderId.isNotEmpty;
}

/// Which festival data folder is being managed in Settings.
enum FestivalAccessFolderKind {
  master,
  artists,
  schedule,
  descriptions,
  alerts,
  reports;

  String get settingsLabel {
    switch (this) {
      case FestivalAccessFolderKind.master:
        return 'Master';
      case FestivalAccessFolderKind.artists:
        return 'Artists';
      case FestivalAccessFolderKind.schedule:
        return 'Schedule';
      case FestivalAccessFolderKind.descriptions:
        return 'Descriptions';
      case FestivalAccessFolderKind.alerts:
        return 'Alerts';
      case FestivalAccessFolderKind.reports:
        return 'Reports';
    }
  }

  String get grantButtonLabel {
    switch (this) {
      case FestivalAccessFolderKind.master:
        return 'Grant Master Access Rights';
      case FestivalAccessFolderKind.artists:
        return 'Grant Artists Access Rights';
      case FestivalAccessFolderKind.schedule:
        return 'Grant Schedule Access Rights';
      case FestivalAccessFolderKind.descriptions:
        return 'Grant Description Access Rights';
      case FestivalAccessFolderKind.alerts:
        return 'Grant Alert Monitoring Access Rights';
      case FestivalAccessFolderKind.reports:
        return 'Grant Reports Access Rights';
    }
  }

  String get grantDialogBody {
    switch (this) {
      case FestivalAccessFolderKind.reports:
        return 'Paste the collaborator’s Dropbox account ID from Request access. '
            'Dropbox will send an invitation. They must accept before they can '
            'open the Reports section (write access to the reports folder).';
      default:
        return 'Paste the collaborator’s Dropbox account ID from Request access. '
            'Dropbox will send an invitation. They must accept before they can '
            'edit ${settingsLabel.toLowerCase()} files.';
    }
  }

  String get inviteTargetPhrase {
    switch (this) {
      case FestivalAccessFolderKind.reports:
        return 'the Reports folder';
      default:
        return '$settingsLabel files';
    }
  }
}
